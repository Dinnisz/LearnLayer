import { Hono } from "hono";
import { loadConfig, type PlanConfig } from "./config";
import {
  iso,
  randomCode,
  randomId,
  randomToken,
  safeEqual,
  sha256Hex,
  signAccessToken,
  verifyAccessToken,
  verifyPaddleSignature,
} from "./crypto";
import { postGate } from "./gate";
import { emailDomain, log } from "./log";
import { applyPaddleNotification, createCheckout, type PaddleNotification } from "./paddle";
import { proxyModel, spendGateName } from "./proxy";
import { repoFor, resetMemory } from "./db/repo";
import type { Env, Repo, Subscription, User } from "./types";

const mailbox = new Map<string, string>();

export function resetMailbox(): void {
  mailbox.clear();
}

export function createApp(): Hono<{ Bindings: Env }> {
  const app = new Hono<{ Bindings: Env }>();

  app.use("*", async (c, next) => {
    const started = Date.now();
    await next();
    if (c.req.path === "/health") return;
    log("http", { method: c.req.method, path: c.req.path, status: c.res.status, ms: Date.now() - started });
  });

  app.get("/health", (c) => c.json({ ok: true, service: "learnlayer-api" }));

  app.get("/v1/plans", (c) => {
    const config = loadConfig(c.env);
    return c.json({
      currency: "EUR",
      plans: [publicPlan(config.plans.free), publicPlan(config.plans.paid)],
    });
  });

  app.post("/v1/auth/email/start", async (c) => {
    const secret = requireSecret(c.env);
    if (secret instanceof Response) return secret;
    const body = await readJson(c);
    const email = normalizeEmail(body.email);
    if (!email) return fail(c, 400, "bad_email", "Enter the email address you want to use.");
    const config = loadConfig(c.env);
    const ip = c.req.header("cf-connecting-ip") ?? "local";
    const ipLimit = await postGate(c.env, `auth-ip:${ip}`, "/rate", { limit: config.authPerHour, windowMs: 60 * 60 * 1000 });
    if (!ipLimit.ok) return fail(c, 429, "rate_limited", "Too many attempts. Wait a minute and try again.");
    const emailLimit = await postGate(c.env, `auth:${email}`, "/rate", { limit: config.authPerHour, windowMs: 60 * 60 * 1000 });
    if (!emailLimit.ok) return fail(c, 429, "rate_limited", "Too many attempts. Wait a minute and try again.");

    const repo = repoFor(c.env);
    const now = new Date();
    const previous = await repo.latestLiveCode(email, now);
    if (previous && now.getTime() - previous.createdAt.getTime() < config.resendGapMs) {
      return c.json({ ok: true });
    }
    const code = randomCode();
    const id = randomId();
    await repo.insertCode({
      id,
      email,
      codeHash: await sha256Hex(`${secret}:code:${email}:${code}`),
      expiresAt: new Date(now.getTime() + config.codeTtlSeconds * 1000),
      attempts: 0,
      consumedAt: null,
      createdAt: now,
    });
    try {
      await deliverCode(c.env, email, code, id);
    } catch {
      return fail(c, 502, "email_failed", "The code couldn’t be sent. Try again.");
    }
    log("auth.code.sent", { domain: emailDomain(email) });
    if (c.env.ENVIRONMENT === "development") return c.json({ ok: true, devCode: code });
    return c.json({ ok: true });
  });

  app.post("/v1/auth/email/verify", async (c) => {
    const secret = requireSecret(c.env);
    if (secret instanceof Response) return secret;
    const body = await readJson(c);
    const email = normalizeEmail(body.email);
    const code = typeof body.code === "string" ? body.code.trim() : "";
    if (!email || !/^\d{6}$/.test(code)) return fail(c, 400, "bad_code", "That code didn’t work. Try again.");
    const config = loadConfig(c.env);
    const verifyIp = c.req.header("cf-connecting-ip") ?? "local";
    const verifyLimit = await postGate(c.env, `verify-ip:${verifyIp}`, "/rate", { limit: config.authPerHour * 4, windowMs: 60 * 60 * 1000 });
    if (!verifyLimit.ok) return fail(c, 429, "rate_limited", "Too many attempts. Wait a minute and try again.");
    const repo = repoFor(c.env);
    const now = new Date();
    const row = await repo.latestLiveCode(email, now);
    const hash = await sha256Hex(`${secret}:code:${email}:${code}`);
    if (!row || row.attempts >= config.codeMaxAttempts || !safeEqual(row.codeHash, hash)) {
      if (row && !safeEqual(row.codeHash, hash)) await repo.incrementCodeAttempts(row.id);
      return fail(c, 400, "bad_code", "That code didn’t work. Try again.");
    }
    await repo.consumeCode(row.id, now);
    let user = await repo.findUserByEmail(email);
    if (!user) {
      user = { id: randomId(), email, createdAt: now };
      await repo.insertUser(user);
    }
    const deviceName = typeof body.deviceName === "string" && body.deviceName.trim() ? body.deviceName.trim().slice(0, 80) : "Mac";
    const deviceId = randomId();
    await repo.insertDevice({ id: deviceId, userId: user.id, name: deviceName, createdAt: now, lastSeenAt: now });
    const tokens = await issueTokens(repo, user, deviceId, secret, config.accessTtlSeconds, config.refreshTtlSeconds, now);
    log("auth.verified", { userId: user.id, domain: emailDomain(email) });
    return c.json(tokens);
  });

  app.post("/v1/auth/refresh", async (c) => {
    const secret = requireSecret(c.env);
    if (secret instanceof Response) return secret;
    const body = await readJson(c);
    const refreshToken = typeof body.refreshToken === "string" ? body.refreshToken : "";
    if (!refreshToken) return fail(c, 401, "unauthorized", "Sign in again.");
    const repo = repoFor(c.env);
    const now = new Date();
    const session = await repo.findSessionByHash(await sha256Hex(`${secret}:refresh:${refreshToken}`));
    if (!session || session.revokedAt || session.expiresAt <= now) return fail(c, 401, "unauthorized", "Sign in again.");
    const user = await repo.findUserById(session.userId);
    if (!user) return fail(c, 401, "unauthorized", "Sign in again.");
    await repo.revokeSession(session.id, now);
    await repo.touchDevice(session.deviceId, now);
    const config = loadConfig(c.env);
    const tokens = await issueTokens(repo, user, session.deviceId, secret, config.accessTtlSeconds, config.refreshTtlSeconds, now);
    return c.json(tokens);
  });

  app.post("/v1/auth/logout", async (c) => {
    const secret = requireSecret(c.env);
    if (secret instanceof Response) return secret;
    const auth = await readAuth(c, secret);
    if (auth instanceof Response) return c.json({ ok: true });
    const body = await readJson(c);
    const repo = repoFor(c.env);
    if (typeof body.refreshToken === "string" && body.refreshToken) {
      const session = await repo.findSessionByHash(await sha256Hex(`${secret}:refresh:${body.refreshToken}`));
      if (session && session.userId === auth.userId) await repo.revokeSession(session.id, new Date());
    }
    return c.json({ ok: true });
  });

  app.post("/v1/auth/apple", (c) =>
    fail(c, 501, "not_implemented", "Sign in with Apple is not configured yet."),
  );

  app.get("/v1/me", async (c) => {
    const opened = await openAccount(c);
    if (opened instanceof Response) return opened;
    return c.json(await accountPayload(opened.repo, opened.user, opened.plan, new Date()));
  });

  app.post("/v1/billing/checkout", async (c) => {
    const opened = await openAccount(c);
    if (opened instanceof Response) return opened;
    const body = await readJson(c);
    const interval = body.interval === "year" ? "year" : body.interval === "month" ? "month" : null;
    if (!interval) return fail(c, 400, "bad_request", "Choose a monthly or yearly plan.");
    if (opened.plan.id === "paid") return fail(c, 409, "already_subscribed", "You already have an active plan.");
    const result = await createCheckout(c.env, loadConfig(c.env), opened.user, interval);
    if (result.unpriced) return fail(c, 409, "yearly_unpriced", "The yearly price isn’t set yet.");
    if (result.misconfigured) return fail(c, 503, "payments_not_configured", "Paddle isn’t configured yet.");
    log("billing.checkout", { userId: opened.user.id, interval, stub: result.stub });
    return c.json({ url: result.url, stub: result.stub });
  });

  app.post("/v1/paddle/webhook", async (c) => {
    const secret = c.env.PADDLE_WEBHOOK_SECRET;
    if (!secret) return fail(c, 503, "payments_not_configured", "Paddle isn’t configured yet.");
    const raw = await c.req.text();
    const ok = await verifyPaddleSignature(raw, c.req.header("paddle-signature"), secret, Math.floor(Date.now() / 1000));
    if (!ok) return fail(c, 401, "bad_signature", "The webhook signature didn’t match.");
    let notification: PaddleNotification;
    try {
      notification = JSON.parse(raw) as PaddleNotification;
    } catch {
      return fail(c, 400, "bad_request", "The webhook was not JSON.");
    }
    const eventId = notification.event_id;
    if (!eventId) return fail(c, 400, "bad_request", "The webhook had no event id.");
    const repo = repoFor(c.env);
    if (await repo.hasPaddleEvent(eventId)) return c.json({ ok: true, duplicate: true });
    const applied = await applyPaddleNotification(repo, notification, new Date());
    await repo.recordPaddleEvent(eventId, notification.event_type ?? "unknown", new Date());
    log("billing.webhook", { eventId, type: notification.event_type ?? "", applied });
    return c.json({ ok: true, applied });
  });

  app.post("/v1/chat/completions", async (c) => {
    const opened = await openAccount(c);
    if (opened instanceof Response) return opened;
    return proxyModel(c, opened.repo, { userId: opened.user.id, plan: opened.plan }, "chat");
  });

  app.post("/v1/audio/speech", async (c) => {
    const opened = await openAccount(c);
    if (opened instanceof Response) return opened;
    return proxyModel(c, opened.repo, { userId: opened.user.id, plan: opened.plan }, "speech");
  });

  app.post("/v1/test/reset", async (c) => {
    if (c.env.ENVIRONMENT !== "test") return c.notFound();
    if (c.req.header("x-test-token") !== c.env.AUTH_SECRET) return fail(c, 401, "unauthorized", "Sign in again.");
    resetMemory();
    resetMailbox();
    await postGate(c.env, spendGateName(new Date()), "/reset", {});
    return c.json({ ok: true });
  });

  app.get("/v1/test/mailbox", (c) => {
    if (c.env.ENVIRONMENT !== "test") return c.notFound();
    if (c.req.header("x-test-token") !== c.env.AUTH_SECRET) return fail(c, 401, "unauthorized", "Sign in again.");
    const email = normalizeEmail(c.req.query("email"));
    if (!email) return fail(c, 400, "bad_email", "Enter the email address you want to use.");
    return c.json({ code: mailbox.get(email) ?? null });
  });

  return app;
}

function publicPlan(plan: PlanConfig) {
  return {
    id: plan.id,
    name: plan.name,
    monthlyPriceCents: plan.monthlyPriceCents,
    yearlyPriceCents: plan.yearlyPriceCents,
    currency: plan.currency,
    dailyRequestLimit: plan.dailyRequestLimit,
    monthlyRequestLimit: plan.monthlyRequestLimit,
    monthlyCostLimitUsdMicros: plan.monthlyCostLimitUsdMicros,
  };
}

async function accountPayload(repo: Repo, user: User, plan: PlanConfig, now: Date) {
  const totals = await repo.usageTotals(user.id, now);
  const sub = await repo.getSubscription(user.id);
  return {
    user: { id: user.id, email: user.email },
    plan: {
      id: plan.id,
      status: sub?.status ?? "active",
      interval: sub?.interval ?? null,
      renewsAt: sub?.currentPeriodEnd ? iso(sub.currentPeriodEnd) : null,
    },
    usage: {
      dailyRequests: totals.dailyRequests,
      dailyLimit: plan.dailyRequestLimit,
      monthlyRequests: totals.monthlyRequests,
      monthlyLimit: plan.monthlyRequestLimit,
      monthlyCostUsdMicros: totals.monthlyCostMicros,
      monthlyCostLimitUsdMicros: plan.monthlyCostLimitUsdMicros,
      resetsDailyAt: iso(nextUtcDay(now)),
      resetsMonthlyAt: iso(nextUtcMonth(now)),
    },
  };
}

function nextUtcDay(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + 1));
}

function nextUtcMonth(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1));
}

export function effectivePlan(sub: Subscription | null, plans: { free: PlanConfig; paid: PlanConfig }, now: Date): PlanConfig {
  if (!sub || sub.plan !== "paid") return plans.free;
  if (sub.status === "active" || sub.status === "trialing") return plans.paid;
  if (sub.currentPeriodEnd && sub.currentPeriodEnd > now) return plans.paid;
  return plans.free;
}

async function openAccount(c: { env: Env; req: { header: (name: string) => string | undefined }; json: (body: unknown, status?: number) => Response }) {
  const secret = requireSecret(c.env);
  if (secret instanceof Response) return secret;
  const auth = await readAuth(c, secret);
  if (auth instanceof Response) return auth;
  const repo = repoFor(c.env);
  const user = await repo.findUserById(auth.userId);
  if (!user) return fail(c, 401, "unauthorized", "Sign in again.");
  const config = loadConfig(c.env);
  const plan = effectivePlan(await repo.getSubscription(user.id), config.plans, new Date());
  return { repo, user, plan, userId: user.id };
}

async function issueTokens(repo: Repo, user: User, deviceId: string, secret: string, accessTtl: number, refreshTtl: number, now: Date) {
  const refreshToken = randomToken();
  const access = await signAccessToken({ sub: user.id, did: deviceId }, secret, accessTtl, Math.floor(now.getTime() / 1000));
  await repo.insertSession({
    id: randomId(),
    userId: user.id,
    deviceId,
    refreshHash: await sha256Hex(`${secret}:refresh:${refreshToken}`),
    expiresAt: new Date(now.getTime() + refreshTtl * 1000),
    revokedAt: null,
    createdAt: now,
  });
  return {
    accessToken: access.token,
    refreshToken,
    accessExpiresAt: iso(new Date(access.exp * 1000)),
    user: { id: user.id, email: user.email },
  };
}

async function readAuth(
  c: { req: { header: (name: string) => string | undefined }; json: (body: unknown, status?: number) => Response },
  secret: string,
): Promise<{ userId: string; deviceId: string } | Response> {
  const header = c.req.header("authorization") ?? "";
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (!match) return fail(c, 401, "unauthorized", "Sign in again.");
  const claims = await verifyAccessToken(match[1], secret);
  if (!claims) return fail(c, 401, "unauthorized", "Sign in again.");
  return { userId: claims.sub, deviceId: claims.did };
}

function requireSecret(env: Env): string | Response {
  if (!env.AUTH_SECRET) {
    return Response.json({ error: { code: "misconfigured", message: "Auth is not configured." } }, { status: 500 });
  }
  return env.AUTH_SECRET;
}

async function readJson(c: { req: { json: () => Promise<unknown> } }): Promise<Record<string, unknown>> {
  try {
    const value = await c.req.json();
    return value && typeof value === "object" ? (value as Record<string, unknown>) : {};
  } catch {
    return {};
  }
}

function normalizeEmail(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const email = value.trim().toLowerCase();
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return null;
  return email;
}

async function deliverCode(env: Env, email: string, code: string, id: string): Promise<void> {
  if (env.ENVIRONMENT === "test") {
    mailbox.set(email, code);
    return;
  }
  if (!env.RESEND_API_KEY) {
    if (env.ENVIRONMENT === "development") return;
    throw new Error("resend missing");
  }
  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${env.RESEND_API_KEY}`,
      "Content-Type": "application/json",
      "Idempotency-Key": id,
    },
    body: JSON.stringify({
      from: env.RESEND_FROM ?? "LearnLayer <hello@example.com>",
      to: [email],
      subject: "Your LearnLayer code",
      text: `Your LearnLayer sign-in code is ${code}. It expires in 10 minutes. If you didn’t ask for it, you can ignore this email.`,
    }),
  });
  if (!response.ok) throw new Error(`resend ${response.status}`);
}

function fail(c: { json: (body: unknown, status?: number) => Response }, status: number, code: string, message: string): Response {
  return c.json({ error: { code, message } }, status);
}
