import type { Context } from "hono";
import { loadConfig, type PlanConfig } from "./config";
import { randomId } from "./crypto";
import { postGate } from "./gate";
import { log } from "./log";
import { estimateChatMicros, estimateSpeechMicros, usageFromJson, usageFromSSE, type ReportedUsage } from "./pricing";
import { applyModel, enforceModel, parseArea, parseRoute } from "./routing";
import type { Env, Repo } from "./types";

interface Account {
  userId: string;
  plan: PlanConfig;
}

export function quotaCode(totals: { dailyRequests: number; monthlyRequests: number; monthlyCostMicros: number }, estimate: number, plan: PlanConfig): string | null {
  if (totals.dailyRequests >= plan.dailyRequestLimit) return "quota_daily";
  if (totals.monthlyRequests >= plan.monthlyRequestLimit) return "quota_monthly";
  if (totals.monthlyCostMicros + estimate > plan.monthlyCostLimitUsdMicros) return "quota_cost";
  return null;
}

function clientIp(request: Request): string {
  return request.headers.get("cf-connecting-ip") ?? "local";
}

export async function proxyModel(
  c: Context<{ Bindings: Env }>,
  repo: Repo,
  account: Account,
  kind: "chat" | "speech",
): Promise<Response> {
  const env = c.env;
  const config = loadConfig(env);
  if (!env.OPENROUTER_API_KEY) return c.json({ error: { code: "misconfigured", message: "The model service is not configured." } }, 503);
  if (config.spendKillSwitch || c.req.header("x-test-kill") === "1" && env.ENVIRONMENT === "test") {
    return c.json({ error: { code: "spend_kill", message: "LearnLayer is paused right now. Try again later." } }, 503);
  }

  const length = Number(c.req.header("content-length") ?? "0");
  if (length > 12_000_000) return c.json({ error: { code: "too_large", message: "That request is too large." } }, 413);

  const ip = clientIp(c.req.raw);
  const ipGate = await postGate(env, `ip:${ip}`, "/rate", { limit: config.rateIpPerMinute, windowMs: 60_000 });
  if (!ipGate.ok) return rateLimited(c);
  const userGate = await postGate(env, `user:${account.userId}`, "/rate", { limit: config.rateUserPerMinute, windowMs: 60_000 });
  if (!userGate.ok) return rateLimited(c);

  let body: Record<string, unknown>;
  try {
    body = (await c.req.json()) as Record<string, unknown>;
  } catch {
    return c.json({ error: { code: "bad_request", message: "The request was not JSON." } }, 400);
  }

  const requested = typeof body.model === "string" ? body.model : "";
  const hasFigure = c.req.header("x-learnlayer-figure") === "1";
  const choice = enforceModel({
    requested,
    plan: account.plan,
    purpose: kind,
    area: parseArea(c.req.header("x-learnlayer-area")),
    route: parseRoute(c.req.header("x-learnlayer-route")),
    hasFigure,
  });
  if (kind === "chat") applyModel(body, choice);
  else body.model = choice.model;

  const characters = typeof body.input === "string" ? [...body.input].length : 0;
  const estimate = kind === "speech" ? estimateSpeechMicros(choice.model, characters) : estimateChatMicros(choice.model);
  const totals = await repo.usageTotals(account.userId, new Date());
  const blocked = quotaCode(totals, estimate, account.plan);
  if (blocked) {
    return c.json({ error: { code: blocked, message: quotaMessage(blocked) } }, 402);
  }

  const reserved = await postGate(env, "spend", "/spend", { deltaMicros: estimate, capMicros: config.spendKillMicros });
  if (!reserved.ok) {
    log("spend.kill", { userId: account.userId, totalMicros: reserved.totalMicros });
    return c.json({ error: { code: "spend_kill", message: "LearnLayer is paused right now. Try again later." } }, 503);
  }

  const upstreamUrl = kind === "speech"
    ? "https://openrouter.ai/api/v1/audio/speech"
    : "https://openrouter.ai/api/v1/chat/completions";
  const started = Date.now();
  let upstream: Response;
  try {
    upstream = await fetch(upstreamUrl, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${env.OPENROUTER_API_KEY}`,
        "Content-Type": "application/json",
        "X-Title": "LearnLayer",
      },
      body: JSON.stringify(body),
    });
  } catch (error) {
    await release(env, estimate);
    log("upstream.network", { userId: account.userId, kind, message: error instanceof Error ? error.message : "fetch failed" });
    return c.json({ error: { code: "upstream", message: "The model service didn’t answer." } }, 502);
  }

  if (upstream.status < 200 || upstream.status >= 300 || !upstream.body) {
    await release(env, estimate);
    const text = await upstream.text();
    log("upstream.error", { userId: account.userId, kind, status: upstream.status, model: choice.model });
    return new Response(text, { status: upstream.status, headers: { "content-type": upstream.headers.get("content-type") ?? "application/json" } });
  }

  const requestId = c.req.header("x-request-id") || randomId();
  const streaming = body.stream === true && kind === "chat";
  if (!streaming) {
    const bytes = await upstream.arrayBuffer();
    const usage = readBufferedUsage(bytes, upstream.headers.get("content-type"), estimate);
    c.executionCtx.waitUntil(settle(env, repo, account.userId, requestId, kind, choice.model, estimate, usage));
    log("ai.done", { userId: account.userId, kind, model: choice.model, status: upstream.status, ms: Date.now() - started, costUsdMicros: usage.costUsdMicros });
    return new Response(bytes, { status: upstream.status, headers: passHeaders(upstream) });
  }

  const tapped = tapSSE(upstream.body);
  c.executionCtx.waitUntil((async () => {
    const text = await tapped.finished;
    const parsed = usageFromSSE(text);
    const usage: ReportedUsage = {
      promptTokens: parsed?.promptTokens ?? 0,
      completionTokens: parsed?.completionTokens ?? 0,
      costUsdMicros: parsed?.costUsdMicros ?? estimate,
    };
    await settle(env, repo, account.userId, requestId, kind, choice.model, estimate, usage);
    log("ai.done", { userId: account.userId, kind, model: choice.model, status: 200, ms: Date.now() - started, costUsdMicros: usage.costUsdMicros, stream: true });
  })());
  return new Response(tapped.stream, { status: upstream.status, headers: passHeaders(upstream) });
}

function quotaMessage(code: string): string {
  if (code === "quota_daily") return "You’ve reached today’s limit. It resets at midnight UTC.";
  if (code === "quota_monthly") return "You’ve used this month’s allowance. Upgrade to keep going.";
  return "You’ve used this month’s included cost. Upgrade to keep going.";
}

function rateLimited(c: Context): Response {
  return c.json({ error: { code: "rate_limited", message: "Too many attempts. Wait a minute and try again." } }, 429);
}

async function release(env: Env, estimate: number): Promise<void> {
  await postGate(env, "spend", "/spend", { deltaMicros: -estimate, capMicros: loadConfig(env).spendKillMicros });
}

async function settle(
  env: Env,
  repo: Repo,
  userId: string,
  requestId: string,
  kind: "chat" | "speech",
  model: string,
  estimate: number,
  usage: ReportedUsage,
): Promise<void> {
  const actual = usage.costUsdMicros ?? estimate;
  await postGate(env, "spend", "/spend", { deltaMicros: actual - estimate, capMicros: loadConfig(env).spendKillMicros });
  await repo.insertUsage({
    id: randomId(),
    userId,
    requestId,
    kind,
    model,
    promptTokens: usage.promptTokens,
    completionTokens: usage.completionTokens,
    costUsdMicros: actual,
    createdAt: new Date(),
  });
}

function readBufferedUsage(bytes: ArrayBuffer, contentType: string | null, estimate: number): ReportedUsage {
  const type = contentType ?? "";
  if (type.includes("audio") || type.includes("octet-stream")) {
    return { promptTokens: 0, completionTokens: 0, costUsdMicros: estimate };
  }
  try {
    const json = JSON.parse(new TextDecoder().decode(bytes)) as { usage?: unknown };
    const parsed = usageFromJson(json.usage);
    return {
      promptTokens: parsed?.promptTokens ?? 0,
      completionTokens: parsed?.completionTokens ?? 0,
      costUsdMicros: parsed?.costUsdMicros ?? estimate,
    };
  } catch {
    return { promptTokens: 0, completionTokens: 0, costUsdMicros: estimate };
  }
}

function passHeaders(upstream: Response): Headers {
  const headers = new Headers();
  const type = upstream.headers.get("content-type");
  if (type) headers.set("content-type", type);
  headers.set("cache-control", "no-store");
  return headers;
}

export function tapSSE(source: ReadableStream<Uint8Array>): { stream: ReadableStream<Uint8Array>; finished: Promise<string> } {
  let resolve: (text: string) => void = () => {};
  const finished = new Promise<string>((done) => {
    resolve = done;
  });
  let text = "";
  const decoder = new TextDecoder();
  const stream = source.pipeThrough(
    new TransformStream<Uint8Array, Uint8Array>({
      transform(chunk, controller) {
        controller.enqueue(chunk);
        text += decoder.decode(chunk, { stream: true });
      },
      flush() {
        text += decoder.decode();
        resolve(text);
      },
    }),
  );
  return { stream, finished };
}
