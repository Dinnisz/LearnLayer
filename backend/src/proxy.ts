import type { Context } from "hono";
import { loadConfig, type PlanConfig } from "./config";
import { randomId } from "./crypto";
import { postGate, readFlags } from "./gate";
import { alert, log } from "./log";
import { notifySpendKill } from "./alerts";
import { estimateChatMicros, estimateSpeechMicros, inputFloorMicros, usageFromJson, usageFromSSE, type ReportedUsage } from "./pricing";
import { applyModel, enforceModel, parseArea, parseRoute, parseStep } from "./routing";
import type { Env, Repo } from "./types";

const MAX_BODY_BYTES = 12_000_000;
const MAX_SPEECH_CHARACTERS = 5_000;
const CHAT_FIELDS = ["model", "messages", "max_tokens", "temperature", "top_p", "stream", "response_format", "stop", "seed"];
const SPEECH_FIELDS = ["model", "input", "voice", "instructions", "response_format", "speed"];
const PROVIDER_SORTS = new Set(["latency", "price", "throughput"]);

/**
 * The `provider` object sent to OpenRouter (ronda 2, M6). A client may only pick the sort order and whether
 * fallbacks are allowed (the app's quickest-first question reading); which providers may see a student's
 * question is the server's: unless OPENROUTER_DATA_COLLECTION is "allow", only providers that neither keep nor
 * train on prompts. Returns null when there is nothing to send.
 */
export function providerPreferences(raw: unknown, env: Pick<Env, "OPENROUTER_DATA_COLLECTION">): Record<string, unknown> | null {
  const out: Record<string, unknown> = {};
  if (raw && typeof raw === "object" && !Array.isArray(raw)) {
    const asked = raw as Record<string, unknown>;
    if (typeof asked.sort === "string" && PROVIDER_SORTS.has(asked.sort)) out.sort = asked.sort;
    if (typeof asked.allow_fallbacks === "boolean") out.allow_fallbacks = asked.allow_fallbacks;
  }
  if (env.OPENROUTER_DATA_COLLECTION?.trim().toLowerCase() !== "allow") out.data_collection = "deny";
  return Object.keys(out).length > 0 ? out : null;
}

/** The spend counter is per calendar month (UTC), so the kill threshold is a monthly budget, not a lifetime one. */
export function spendGateName(at: Date): string {
  return `spend:${at.getUTCFullYear()}-${String(at.getUTCMonth() + 1).padStart(2, "0")}`;
}

function pick(source: Record<string, unknown>, keys: string[]): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const key of keys) if (key in source) out[key] = source[key];
  return out;
}

function tooLarge(c: Context): Response {
  return c.json({ error: { code: "too_large", message: "That request is too large." } }, 413);
}

interface Account {
  userId: string;
  plan: PlanConfig;
}

export function quotaCode(
  totals: { dailyCostMicros: number; weeklyCostMicros: number; monthlyCostMicros: number; dailyRequests: number },
  estimate: number,
  plan: PlanConfig,
  continuation = false,
): string | null {
  const cap = (limit: number) => (continuation ? Math.floor(limit * 1.1) : limit);
  if (totals.dailyCostMicros + estimate > cap(plan.dailyCostLimitUsdMicros)) return "quota_daily";
  if (plan.weeklyCostLimitUsdMicros != null && totals.weeklyCostMicros + estimate > cap(plan.weeklyCostLimitUsdMicros)) {
    return "quota_weekly";
  }
  if (totals.monthlyCostMicros + estimate > cap(plan.monthlyCostLimitUsdMicros)) return "quota_monthly";
  if (totals.dailyRequests >= plan.dailyRequestBackstop) return "quota_daily";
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
  if (config.spendKillSwitch || c.req.header("x-test-kill") === "1" && env.ENVIRONMENT === "test" || (await readFlags(env)).paused) {
    return c.json({ error: { code: "spend_kill", message: "LearnLayer is paused right now. Try again later." } }, 503);
  }

  const length = Number(c.req.header("content-length") ?? "0");
  if (length > MAX_BODY_BYTES) return tooLarge(c);

  const ip = clientIp(c.req.raw);
  const ipGate = await postGate(env, `ip:${ip}`, "/rate", { limit: config.rateIpPerMinute, windowMs: 60_000 });
  if (!ipGate.ok) return rateLimited(c);
  const userGate = await postGate(env, `user:${account.userId}`, "/rate", { limit: config.rateUserPerMinute, windowMs: 60_000 });
  if (!userGate.ok) return rateLimited(c);

  // Content-Length can be absent (chunked) or wrong, so the real size is checked after reading.
  let raw: string;
  let parsed: unknown;
  try {
    raw = await c.req.text();
    if (raw.length > MAX_BODY_BYTES) return tooLarge(c);
    parsed = JSON.parse(raw);
  } catch {
    return c.json({ error: { code: "bad_request", message: "The request was not JSON." } }, 400);
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return c.json({ error: { code: "bad_request", message: "The request was not JSON." } }, 400);
  }
  // Only known fields are forwarded: OpenRouter-specific extras (plugins, provider, models, route)
  // could otherwise change routing or add paid features outside the plan.
  const body = pick(parsed as Record<string, unknown>, kind === "speech" ? SPEECH_FIELDS : CHAT_FIELDS);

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
  if (kind === "speech" && (characters === 0 || characters > MAX_SPEECH_CHARACTERS)) {
    return c.json({ error: { code: "too_large", message: "That text is too long to read aloud." } }, 413);
  }
  if (kind === "chat") {
    body.usage = { include: true };
    const provider = providerPreferences((parsed as Record<string, unknown>).provider, env);
    if (provider) body.provider = provider;
  }
  const estimate = kind === "speech" ? estimateSpeechMicros(choice.model, characters) : estimateChatMicros(choice.model);
  const now = new Date();
  const reserved = await postGate(env, spendGateName(now), "/spend", { deltaMicros: estimate, capMicros: config.spendKillMicros });
  if (!reserved.ok) {
    alert(env, "spend.kill", { userId: account.userId, totalMicros: reserved.totalMicros }, c.executionCtx);
    c.executionCtx.waitUntil(notifySpendKill(env, now, reserved.totalMicros ?? 0).catch(() => undefined));
    return c.json({ error: { code: "spend_kill", message: "LearnLayer is paused right now. Try again later." } }, 503);
  }

  // The quota check and the ledger row happen in one atomic step (row lock per user, or per
  // mailbox for free accounts), so parallel requests can't both slip under the limit. The row
  // starts at the estimated cost; settle() replaces it with the reported cost.
  const requestId = c.req.header("x-request-id") || randomId();
  const usageId = randomId();
  const blocked = await repo.reserveUsage(
    {
      id: usageId,
      userId: account.userId,
      requestId,
      kind,
      model: choice.model,
      promptTokens: 0,
      completionTokens: 0,
      costUsdMicros: estimate,
      createdAt: now,
      area: parseArea(c.req.header("x-learnlayer-area")),
      route: kind === "chat" ? parseRoute(c.req.header("x-learnlayer-route")) : null,
      step: parseStep(c.req.header("x-learnlayer-step")),
      continuation: c.req.header("x-learnlayer-continuation") === "1",
    },
    {
      dailyCostMicros: account.plan.dailyCostLimitUsdMicros,
      weeklyCostMicros: account.plan.weeklyCostLimitUsdMicros,
      monthlyCostMicros: account.plan.monthlyCostLimitUsdMicros,
      dailyRequestBackstop: account.plan.dailyRequestBackstop,
      continuation: c.req.header("x-learnlayer-continuation") === "1",
      perMailbox: account.plan.id === "free",
    },
    now,
  );
  if (blocked) {
    await release(env, estimate, now);
    return c.json({ error: { code: blocked, message: quotaMessage(blocked) } }, 402);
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
    await release(env, estimate, now);
    await repo.deleteUsage(usageId);
    await noteError(repo, account.userId, kind, choice.model, 0);
    log("upstream.network", { userId: account.userId, kind, message: error instanceof Error ? error.message : "fetch failed" });
    return c.json({ error: { code: "upstream", message: "The model service didn’t answer." } }, 502);
  }

  if (upstream.status < 200 || upstream.status >= 300 || !upstream.body) {
    await release(env, estimate, now);
    await repo.deleteUsage(usageId);
    await noteError(repo, account.userId, kind, choice.model, upstream.status);
    const text = await upstream.text();
    log("upstream.error", { userId: account.userId, kind, status: upstream.status, model: choice.model });
    const safe = upstreamFailure(upstream.status, text);
    return c.json({ error: { code: safe.code, message: safe.message } }, safe.status as 400);
  }

  const streaming = body.stream === true && kind === "chat";
  if (!streaming) {
    const bytes = await upstream.arrayBuffer();
    const usage = readBufferedUsage(bytes, upstream.headers.get("content-type"), estimate);
    // Settle before the response returns so /v1/me right after the call already
    // shows the reported cost, not the reservation estimate.
    await settle(env, repo, usageId, estimate, usage, now);
    log("ai.done", { userId: account.userId, kind, model: choice.model, status: upstream.status, ms: Date.now() - started, costUsdMicros: usage.costUsdMicros });
    return new Response(bytes, { status: upstream.status, headers: passHeaders(upstream) });
  }

  // The ledger is settled before the stream closes, while the request is still open: work left
  // for waitUntil after the last byte races the client's next call (and workerd refuses request
  // streams once the response is done).
  const tapped = tapSSE(upstream.body, async (text, cancelled) => {
    const parsed = usageFromSSE(text);
    // No usage chunk (the client hung up, or the stream was cut): OpenRouter still bills the request. It is settled
    // now at no less than what its input costs, then corrected to the real cost from OpenRouter's generation stats.
    const missing = parsed?.costUsdMicros == null;
    const usage: ReportedUsage = {
      promptTokens: parsed?.promptTokens ?? 0,
      completionTokens: parsed?.completionTokens ?? 0,
      costUsdMicros: missing ? Math.max(estimate, inputFloorMicros(choice.model, raw.length)) : parsed.costUsdMicros,
      cachedTokens: parsed?.cachedTokens ?? 0,
    };
    await settle(env, repo, usageId, estimate, usage, now);
    log("ai.done", { userId: account.userId, kind, model: choice.model, status: 200, ms: Date.now() - started, costUsdMicros: usage.costUsdMicros, stream: true, cancelled, usageMissing: missing });
    const generation = missing ? generationIdFromSSE(text) : null;
    if (generation) {
      c.executionCtx.waitUntil(
        correctFromGeneration(env, repo, usageId, usage, generation, now).catch((error) =>
          log("ai.correct_failed", { message: error instanceof Error ? error.message : "correct failed" }),
        ),
      );
    }
  });
  c.executionCtx.waitUntil(tapped.finished);
  return new Response(tapped.stream, { status: upstream.status, headers: passHeaders(upstream) });
}

/**
 * What a client sees when OpenRouter refuses or fails (ronda 2, B3). Never OpenRouter's raw body: its `metadata`
 * carries the provider's own response and names. A request the client can fix (400, 404, 413, 422) keeps its status
 * and OpenRouter's short message, which the app reads ("Reasoning is mandatory", a schema that is too large). Our own
 * account's problems (401, 403: the server key; 402: OpenRouter credit) are not the student's: they become 503, so
 * the app neither signs out nor offers an upgrade. A 429 or a 5xx keeps its status, so the app may try another
 * provider; anything else is a 502.
 */
export function upstreamFailure(status: number, body: string): { status: number; code: string; message: string } {
  if ([400, 404, 413, 422].includes(status)) {
    let message = "";
    try {
      const parsed = JSON.parse(body) as { error?: { message?: unknown } };
      if (typeof parsed?.error?.message === "string") message = parsed.error.message;
    } catch {
      // Not JSON: keep the generic message.
    }
    message = message.replace(/\p{Cc}+/gu, " ").trim().slice(0, 300);
    return { status, code: "upstream_rejected", message: message || "The model refused this request." };
  }
  if (status === 401 || status === 402 || status === 403) {
    return { status: 503, code: "upstream_unavailable", message: "The model service is unavailable right now. Try again later." };
  }
  if (status === 429) return { status: 429, code: "upstream_busy", message: "The model is busy. Try again in a moment." };
  return { status: status >= 500 && status <= 599 ? status : 502, code: "upstream", message: "The model service failed. Try again." };
}

/** Replaces a provisional cost with the one OpenRouter reports for the generation, in the ledger and the spend gate. */
async function correctFromGeneration(env: Env, repo: Repo, usageId: string, usage: ReportedUsage, generation: string, at: Date): Promise<void> {
  const real = await generationCostMicros(env.OPENROUTER_API_KEY ?? "", generation);
  const provisional = usage.costUsdMicros ?? 0;
  if (real == null || real === provisional) return;
  await settle(env, repo, usageId, provisional, { ...usage, costUsdMicros: real }, at);
  log("ai.cost_corrected", { generation, from: provisional, to: real });
}

/** Counted for the admin panel's error rate. Never allowed to turn an upstream error into a 500. */
async function noteError(repo: Repo, userId: string, kind: "chat" | "speech", model: string, status: number): Promise<void> {
  try {
    await repo.recordModelError({ id: randomId(), userId, kind, model, status, createdAt: new Date() });
  } catch (error) {
    log("ai.error_not_recorded", { message: error instanceof Error ? error.message : "insert failed" });
  }
}

function quotaMessage(code: string): string {
  if (code === "quota_daily") return "You’ve used today’s credits. They reset at midnight UTC.";
  if (code === "quota_weekly") return "You’ve used this week’s credits. They reset on Monday at 00:00 UTC.";
  if (code === "quota_monthly") return "You’ve used this month’s credits. Upgrade to keep going, or wait until next month.";
  // Older clients may still send/receive quota_cost.
  if (code === "quota_cost") return "You’ve used this month’s credits. Upgrade to keep going, or wait until next month.";
  return "You’ve used your included credits. Upgrade to keep going.";
}

function rateLimited(c: Context): Response {
  return c.json({ error: { code: "rate_limited", message: "Too many attempts. Wait a minute and try again." } }, 429);
}

async function release(env: Env, estimate: number, at: Date): Promise<void> {
  await postGate(env, spendGateName(at), "/spend", { deltaMicros: -estimate, capMicros: loadConfig(env).spendKillMicros });
}

async function settle(env: Env, repo: Repo, usageId: string, estimate: number, usage: ReportedUsage, at: Date): Promise<void> {
  const actual = usage.costUsdMicros ?? estimate;
  await postGate(env, spendGateName(at), "/spend", { deltaMicros: actual - estimate, capMicros: loadConfig(env).spendKillMicros });
  await repo.updateUsage(usageId, { promptTokens: usage.promptTokens, completionTokens: usage.completionTokens, costUsdMicros: actual, cachedTokens: usage.cachedTokens ?? 0 });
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
      cachedTokens: parsed?.cachedTokens ?? 0,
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

/**
 * Passes the stream through, collecting its text. `onEnd` runs exactly once: before the stream closes when it is read
 * to the end, or after the client cancels it (`cancelled`), so a dropped connection is still settled and `finished`
 * always resolves.
 */
export function tapSSE(
  source: ReadableStream<Uint8Array>,
  onEnd: (text: string, cancelled: boolean) => Promise<void>,
): { stream: ReadableStream<Uint8Array>; finished: Promise<string> } {
  let resolve: (text: string) => void = () => {};
  const finished = new Promise<string>((done) => {
    resolve = done;
  });
  let text = "";
  let ended = false;
  const decoder = new TextDecoder();
  const end = async (cancelled: boolean) => {
    if (ended) return;
    ended = true;
    text += decoder.decode();
    try {
      await onEnd(text, cancelled);
    } catch (error) {
      log("ai.settle_failed", { message: error instanceof Error ? error.message : "settle failed" });
    }
    resolve(text);
  };
  const reader = source.getReader();
  const stream = new ReadableStream<Uint8Array>({
    async pull(controller) {
      const { done, value } = await reader.read();
      if (done) {
        await end(false);
        controller.close();
        return;
      }
      text += decoder.decode(value, { stream: true });
      controller.enqueue(value);
    },
    async cancel(reason) {
      // Stops the upstream read, then settles with what arrived; the request itself is already billed.
      await reader.cancel(reason).catch(() => undefined);
      await end(true);
    },
  }, { highWaterMark: 0 });
  return { stream, finished };
}

/** The OpenRouter generation id ("gen-…") of a streamed answer, from its first chunk. */
export function generationIdFromSSE(text: string): string | null {
  const match = /"id"\s*:\s*"(gen-[A-Za-z0-9_-]{1,120})"/.exec(text);
  return match ? match[1] : null;
}

/**
 * The real cost of one generation in USD micros, from OpenRouter's generation stats, which appear a moment after the
 * request ends: asked up to three times. Null when it never answers.
 */
export async function generationCostMicros(apiKey: string, id: string, delaysMs: number[] = [500, 1500, 3000]): Promise<number | null> {
  for (const delay of delaysMs) {
    await new Promise((done) => setTimeout(done, delay));
    try {
      const response = await fetch(`https://openrouter.ai/api/v1/generation?id=${encodeURIComponent(id)}`, {
        headers: { Authorization: `Bearer ${apiKey}` },
      });
      if (!response.ok) continue;
      const body = (await response.json()) as { data?: { total_cost?: unknown } };
      const total = body.data?.total_cost;
      if (typeof total === "number" && Number.isFinite(total) && total >= 0) return Math.round(total * 1_000_000);
    } catch {
      // Network trouble: try again, then fall back to the input floor.
    }
  }
  return null;
}
