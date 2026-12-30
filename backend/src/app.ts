import { Hono, type Context } from "hono";
import { appRedirectFor, configuredDownload, createWebSession, exchangeAppCode, issueSession, linkSignIn, loginPath, readHandoff } from "./accounts";
import { clearSessionCookies, cookieSecure, corsHeaders, readCookie, sessionCookies } from "./cookies";
import { currencyForCountry, loadConfig, taxIncludedIn, type Currency, type PlanConfig } from "./config";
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
import { clearFlagsCache, postGate } from "./gate";
import { registerAdminRoutes } from "./admin";
import { registerClientErrorRoutes } from "./clientErrors";
import { countSignup, normalizeCode, registerGrowthRoutes } from "./growth";
import { registerReportRoutes } from "./reports";
import { checkCostAlerts, testOutbox } from "./alerts";
import { alert, emailDomain, log } from "./log";
import { canonicalEmail } from "./email";
import { registerProdRoutes } from "./prod";
import { clearOidcCache } from "./oidc";
import { acceptPostedIdentity, appleConfigured, beginOAuth, finishApple, finishGoogle, googleConfigured, postedName, providerFlags } from "./oauth";
import {
  applyPaddleNotification,
  applySubscriptionState,
  cancelSubscription,
  createCheckout,
  createCustomerPortal,
  gbpPriced,
  isSandboxPaddle,
  previewUpgradeToPro,
  upgradeToPro,
  type PaddleNotification,
  type UpgradeFailure,
} from "./paddle";
import { proxyModel, spendGateName } from "./proxy";
import { repoFor, resetMemory } from "./db/repo";
import type { Env, PlanId, Repo, Subscription, User } from "./types";

const mailbox = new Map<string, string>();

/** How long a rotated refresh token may come back (a retry of a lost reply) before it counts as stolen. */
const REFRESH_REUSE_GRACE_MS = 30_000;

export function resetMailbox(): void {
  mailbox.clear();
}

export function createApp(): Hono<{ Bindings: Env }> {
  const app = new Hono<{ Bindings: Env }>();

  app.use("*", async (c, next) => {
    if (c.req.method === "OPTIONS") {
      return c.body(null, 204, corsHeaders(c.env, c.req.header("origin")) ?? {});
    }
    const started = Date.now();
    await next();
    const headers = corsHeaders(c.env, c.req.header("origin"));
    if (headers) {
      for (const [key, value] of Object.entries(headers)) c.res.headers.set(key, value);
    }
    applySecurityHeaders(c.res.headers, c.req.url);
    if (c.req.path.startsWith("/health")) return;
    log("http", { method: c.req.method, path: c.req.path, status: c.res.status, ms: Date.now() - started });
  });

  app.get("/health", (c) => c.json({ ok: true, service: "learnlayer-api" }));

  // Readiness: also proves the database answers. Point uptime checks here.
  app.get("/health/ready", async (c) => {
    const { check, fresh } = checkReady(() => repoFor(c.env).ping());
    const result = await check;
    if (!result.ok) {
      if (fresh) alert(c.env, "health.db_down", { message: result.message }, c.executionCtx);
      return c.json({ ok: false, service: "learnlayer-api", db: "down" }, 503);
    }
    return c.json({ ok: true, service: "learnlayer-api", db: "ok", ms: result.ms, cached: !fresh });
  });

  app.onError((error, c) => {
    alert(c.env, "http.unhandled", { method: c.req.method, path: c.req.path, message: error.message });
    return c.json({ error: { code: "internal", message: "Something went wrong. Try again." } }, 500);
  });

  app.get("/v1/plans", (c) => {
    const config = loadConfig(c.env);
    const requested = (c.req.query("currency") ?? "").toUpperCase();
    const currency = chargeCurrency(c.env, requested, c.req.header("cf-ipcountry"));
    // EUR and GBP: VAT-inclusive ("IVA incluído"). USD: tax added at checkout.
    const taxIncluded = taxIncludedIn(currency);
    return c.json({
      currency,
      taxIncluded,
      taxMode: taxIncluded ? "internal" : "external",
      plans: [
        publicPlan(config.plans.free, currency, taxIncluded),
        publicPlan(config.plans.plus, currency, taxIncluded),
        publicPlan(config.plans.pro, currency, taxIncluded),
      ],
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
    const ipLimit = await postGate(c.env, `email-ip:${ip}`, "/rate", { limit: config.authIpPerHour, windowMs: 60 * 60 * 1000 });
    if (!ipLimit.ok) return fail(c, 429, "rate_limited", "Too many attempts. Wait a minute and try again.");
    const emailLimit = await postGate(c.env, `auth:${canonicalEmail(email)}`, "/rate", { limit: config.authPerHour, windowMs: 60 * 60 * 1000 });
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
    // The attempt is spent before the code is compared, in one atomic step: parallel guesses can't share an attempt,
    // and the right code still only opens one session.
    if (!row || !(await repo.takeCodeAttempt(row.id, config.codeMaxAttempts)) || !safeEqual(row.codeHash, hash)) {
      return fail(c, 400, "bad_code", "That code didn’t work. Try again.");
    }
    if (!(await repo.consumeCodeOnce(row.id, now))) return fail(c, 400, "bad_code", "That code didn’t work. Try again.");
    const linked = await linkSignIn(repo, { provider: "email", subject: email, email, emailVerified: true, name: null, now });
    if (!linked.ok) return fail(c, 400, "bad_code", "That code didn’t work. Try again.");
    const user = linked.user;
    const deviceName = typeof body.deviceName === "string" && body.deviceName.trim() ? body.deviceName.trim().slice(0, 80) : "Mac";
    const tokens = await issueSession(repo, user, deviceName, secret, config.accessTtlSeconds, config.refreshTtlSeconds, now);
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
    if (!session || session.expiresAt <= now) return fail(c, 401, "unauthorized", "Sign in again.");
    if (session.revokedAt) {
      // A rotated token came back. Within a short grace it is a retry of a reply that got lost; later, someone else
      // holds a copy of it, so the whole device is signed out (the real app signs in again).
      if (now.getTime() - session.revokedAt.getTime() > REFRESH_REUSE_GRACE_MS) {
        await repo.revokeDevice(session.userId, session.deviceId, now);
        log("auth.refresh_reused", { userId: session.userId });
      }
      return fail(c, 401, "unauthorized", "Sign in again.");
    }
    const user = await repo.findUserById(session.userId);
    if (!user) return fail(c, 401, "unauthorized", "Sign in again.");
    // Atomic: of two refreshes racing with one token, only one gets new tokens.
    if (!(await repo.revokeSessionOnce(session.id, now))) return fail(c, 401, "unauthorized", "Sign in again.");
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
    if (auth.viaCookie) {
      const blocked = enforceCsrf(c, auth);
      if (blocked) return blocked;
      await repoFor(c.env).revokeWebSession(auth.sessionId, new Date());
      setCookies(c, clearSessionCookies(cookieSecure(c.env, c.req.url)));
    }
    const body = await readJson(c);
    const repo = repoFor(c.env);
    if (typeof body.refreshToken === "string" && body.refreshToken) {
      const session = await repo.findSessionByHash(await sha256Hex(`${secret}:refresh:${body.refreshToken}`));
      if (session && session.userId === auth.userId) await repo.revokeSession(session.id, new Date());
    }
    return c.json({ ok: true });
  });

  app.get("/v1/auth/providers", (c) => c.json(providerFlags(c.env)));

  app.get("/v1/site", (c) => {
    const config = loadConfig(c.env);
    return c.json({
      downloadUrl: configuredDownload(c.env),
      monthlyPriceCents: config.plans.plus.monthlyPriceCents,
      yearlyPriceCents: config.plans.plus.yearlyPriceCents,
      currency: "EUR",
      plans: [publicPlan(config.plans.free), publicPlan(config.plans.plus), publicPlan(config.plans.pro)],
      paddle: paddleClient(c.env),
    });
  });

  app.get("/v1/auth/google/start", async (c) => startProvider(c, "google"));
  app.get("/v1/auth/apple/start", async (c) => startProvider(c, "apple"));

  app.get("/v1/auth/google/callback", async (c) => {
    const result = await finishGoogle(c.env, repoFor(c.env), new URL(c.req.url).searchParams, c.req.url, new Date());
    return browserResult(c, result);
  });

  app.post("/v1/auth/apple/callback", async (c) => {
    const result = await finishApple(c.env, repoFor(c.env), await readForm(c), new Date());
    return browserResult(c, result);
  });

  app.post("/v1/auth/apple", async (c) => postedIdentity(c, "apple"));
  app.post("/v1/auth/google", async (c) => postedIdentity(c, "google"));

  app.post("/v1/auth/web/email/verify", async (c) => {
    const secret = requireSecret(c.env);
    if (secret instanceof Response) return secret;
    const limited = await limitAuth(c, "web-verify");
    if (limited) return limited;
    const body = await readJson(c);
    const email = normalizeEmail(body.email);
    const code = typeof body.code === "string" ? body.code.trim() : "";
    if (!email || !/^\d{6}$/.test(code)) return fail(c, 400, "bad_code", "That code didn’t work. Try again.");
    const handoff = readHandoff(
      {
        codeChallenge: body.codeChallenge ?? body.code_challenge,
        appState: body.appState ?? body.app_state,
        redirectUri: body.redirectUri ?? body.redirect_uri,
      },
      c.env,
    );
    if (!handoff) return fail(c, 400, "bad_request", "That sign-in link didn’t work. Try again.");
    const config = loadConfig(c.env);
    const repo = repoFor(c.env);
    const now = new Date();
    const row = await repo.latestLiveCode(email, now);
    const hash = await sha256Hex(`${secret}:code:${email}:${code}`);
    // The attempt is spent before the code is compared, in one atomic step: parallel guesses can't share an attempt,
    // and the right code still only opens one session.
    if (!row || !(await repo.takeCodeAttempt(row.id, config.codeMaxAttempts)) || !safeEqual(row.codeHash, hash)) {
      return fail(c, 400, "bad_code", "That code didn’t work. Try again.");
    }
    if (!(await repo.consumeCodeOnce(row.id, now))) return fail(c, 400, "bad_code", "That code didn’t work. Try again.");
    const linked = await linkSignIn(repo, { provider: "email", subject: email, email, emailVerified: true, name: null, now });
    if (!linked.ok) return fail(c, 400, "bad_code", "That code didn’t work. Try again.");
    if (linked.created) await countSignup(repo, body.promo, now);
    const web = await createWebSession(repo, linked.user.id, secret, now);
    const redirect = await appRedirectFor(repo, linked.user, handoff, secret, now);
    setCookies(c, sessionCookies(web.secret, web.csrf, cookieSecure(c.env, c.req.url)));
    log("auth.verified", { userId: linked.user.id, domain: emailDomain(email), web: true });
    return c.json({ ok: true, redirect, user: { id: linked.user.id, email: linked.user.email, name: linked.user.displayName } });
  });

  app.post("/v1/auth/app/token", async (c) => {
    const secret = requireSecret(c.env);
    if (secret instanceof Response) return secret;
    const limited = await limitAuth(c, "app-token");
    if (limited) return limited;
    const body = await readJson(c);
    const code = typeof body.code === "string" ? body.code : "";
    const verifier = typeof body.codeVerifier === "string" ? body.codeVerifier : "";
    const deviceName = typeof body.deviceName === "string" ? body.deviceName : "Mac";
    const config = loadConfig(c.env);
    const exchanged = await exchangeAppCode(
      repoFor(c.env),
      secret,
      code,
      verifier,
      deviceName,
      config.accessTtlSeconds,
      config.refreshTtlSeconds,
      new Date(),
    );
    if (!exchanged.ok) return fail(c, exchanged.status, exchanged.code, exchanged.message);
    return c.json(exchanged.tokens);
  });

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
    const plan = body.plan === "pro" ? "pro" : body.plan === "plus" || body.plan == null ? "plus" : null;
    if (!plan) return fail(c, 400, "bad_request", "Choose the Plus or Pro plan.");
    const requested = typeof body.currency === "string" ? body.currency.toUpperCase() : "";
    const currency = chargeCurrency(c.env, requested, c.req.header("cf-ipcountry"));
    // Plus to Pro changes the subscription that exists (/v1/billing/upgrade), so one account never pays twice.
    if (opened.plan.id !== "free") return fail(c, 409, "already_subscribed", "You already have an active plan.");
    let promo: { code: string; discountId: string | null } | null = null;
    if (body.code != null && body.code !== "") {
      const code = normalizeCode(body.code);
      const found = code ? await opened.repo.findPromoCode(code) : null;
      if (!found?.active) return fail(c, 400, "bad_code", "That code isn't valid.");
      promo = { code: found.code, discountId: found.paddleDiscountId };
    }
    const result = await createCheckout(c.env, loadConfig(c.env), opened.user, interval, plan, currency, promo);
    if (result.unpriced) return fail(c, 409, "yearly_unpriced", "The yearly price isn’t set yet.");
    if (result.misconfigured) return fail(c, 503, "payments_not_configured", "Paddle isn’t configured yet.");
    log("billing.checkout", { userId: opened.user.id, plan, interval, stub: result.stub, code: promo?.code ?? null });
    return c.json({ url: result.url, stub: result.stub, transactionId: result.transactionId, paddle: paddleClient(c.env) });
  });

  app.post("/v1/billing/portal", async (c) => {
    const opened = await openAccount(c);
    if (opened instanceof Response) return opened;
    const sub = await opened.repo.getSubscription(opened.user.id);
    if (!sub?.paddleCustomerId) return fail(c, 409, "no_subscription", "There’s no subscription to manage yet.");
    const url = await createCustomerPortal(c.env, sub.paddleCustomerId);
    if (!url) return fail(c, 503, "payments_not_configured", "Paddle isn’t configured yet.");
    return c.json({ url });
  });

  // Plus to Pro on the subscription the account already has. The preview only asks Paddle for the amount.
  app.post("/v1/billing/upgrade/preview", async (c) => {
    const opened = await openUpgrade(c);
    if (opened instanceof Response) return opened;
    const result = await previewUpgradeToPro(c.env, opened.subscriptionId);
    if (result.ok) return c.json(result.quote);
    if (result.current) await applySubscriptionState(opened.repo, c.env, opened.user.id, result.current, new Date()).catch(() => false);
    return refuseUpgrade(c, result.reason);
  });

  // `maxDueCents` is the amount the student saw and agreed to; the charge is never higher.
  app.post("/v1/billing/upgrade", async (c) => {
    const opened = await openUpgrade(c);
    if (opened instanceof Response) return opened;
    const body = await readJson(c);
    const maxDueCents = body.maxDueCents;
    if (typeof maxDueCents !== "number" || !Number.isInteger(maxDueCents) || maxDueCents < 0) {
      return fail(c, 400, "bad_request", "Confirm the amount first.");
    }
    const result = await upgradeToPro(c.env, opened.subscriptionId, maxDueCents);
    const state = result.ok ? result.subscription : result.current;
    // Paddle's webhook applies the same change, so a failure here only delays it by seconds.
    const applied = state ? await applySubscriptionState(opened.repo, c.env, opened.user.id, state, new Date()).catch(() => false) : false;
    log("billing.upgrade", { userId: opened.user.id, result: result.ok ? "ok" : result.reason, applied });
    if (result.ok) return c.json({ ok: true, active: applied });
    if (result.reason === "unconfirmed") alert(c.env, "billing.upgrade.unconfirmed", { userId: opened.user.id }, c.executionCtx);
    return refuseUpgrade(c, result.reason);
  });

  app.post("/v1/account/delete", async (c) => {
    const opened = await openAccount(c);
    if (opened instanceof Response) return opened;
    const body = await readJson(c);
    if (normalizeEmail(body.confirm) !== opened.user.email) return fail(c, 400, "confirm_email", "Type your email to confirm.");
    // Stop billing first: if Paddle can't confirm the cancel, keep the account so the
    // user isn't charged for something that no longer exists.
    const sub = await opened.repo.getSubscription(opened.user.id);
    const canceled = await cancelSubscription(c.env, sub?.paddleSubscriptionId ?? null);
    if (canceled === "failed") {
      alert(c.env, "account.delete.cancel_failed", { userId: opened.user.id }, c.executionCtx);
      return fail(c, 502, "cancel_failed", "We couldn’t cancel your subscription. Nothing was deleted. Try again.");
    }
    await opened.repo.deleteAccount(opened.user.id);
    setCookies(c, clearSessionCookies(cookieSecure(c.env, c.req.url)));
    log("account.deleted", { userId: opened.user.id });
    return c.json({ ok: true });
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
    // Claim first, then apply: two concurrent deliveries of one event can't both apply it.
    // If applying throws, the claim is released so Paddle's retry can try again.
    if (!(await repo.claimPaddleEvent(eventId, notification.event_type ?? "unknown", new Date()))) {
      return c.json({ ok: true, duplicate: true });
    }
    let applied: boolean;
    try {
      applied = await applyPaddleNotification(repo, notification, new Date(), c.env);
    } catch (error) {
      await repo.releasePaddleEvent(eventId);
      alert(c.env, "billing.webhook.failed", { eventId, type: notification.event_type ?? "" }, c.executionCtx);
      throw error;
    }
    await repo.finishPaddleEvent(eventId, new Date());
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

  registerProdRoutes(app, { openAccount, fail, readJson });
  registerAdminRoutes(app, { openAccount, fail, readJson });
  registerGrowthRoutes(app, { openAccount, fail, readJson });
  registerReportRoutes(app, { openAccount, fail, readJson });
  registerClientErrorRoutes(app, { fail, readJson });

  app.post("/v1/test/reset", async (c) => {
    if (c.env.ENVIRONMENT !== "test") return c.notFound();
    if (c.req.header("x-test-token") !== c.env.AUTH_SECRET) return fail(c, 401, "unauthorized", "Sign in again.");
    resetMemory();
    resetMailbox();
    testOutbox.length = 0;
    await postGate(c.env, "alerts", "/reset", {});
    clearOidcCache();
    clearFlagsCache();
    resetReadyCache();
    await postGate(c.env, spendGateName(new Date()), "/reset", {});
    await postGate(c.env, "flags", "/reset", {});
    return c.json({ ok: true });
  });

  app.post("/v1/test/alerts", async (c) => {
    if (c.env.ENVIRONMENT !== "test") return c.notFound();
    if (c.req.header("x-test-token") !== c.env.AUTH_SECRET) return fail(c, 401, "unauthorized", "Sign in again.");
    const at = c.req.query("at");
    const fired = await checkCostAlerts(c.env, at ? new Date(at) : new Date());
    return c.json({ fired, outbox: testOutbox });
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

/** A currency the caller asks for (EUR, USD, or GBP once priced), else the one for the visitor's country. */
function chargeCurrency(env: Env, requested: string, country: string | undefined): Currency {
  const gbp = gbpPriced(env);
  if (requested === "EUR" || requested === "USD" || (requested === "GBP" && gbp)) return requested;
  return currencyForCountry(country, { gbp });
}

function publicPlan(plan: PlanConfig, currency: Currency = "EUR", taxIncluded = true) {
  const priced = plan.prices[currency];
  const credit = (micros: number | null | undefined) =>
    micros == null ? null : Math.ceil(micros / 10_000);
  return {
    id: plan.id,
    name: plan.name,
    monthlyPriceCents: priced.month,
    yearlyPriceCents: priced.year,
    currency,
    taxIncluded,
    prices: plan.prices,
    // Credit limits (1 credit = $0.01 API cost).
    dailyCreditLimit: credit(plan.dailyCostLimitUsdMicros),
    weeklyCreditLimit: credit(plan.weeklyCostLimitUsdMicros),
    monthlyCreditLimit: credit(plan.monthlyCostLimitUsdMicros),
    dailyCostLimitUsdMicros: plan.dailyCostLimitUsdMicros,
    weeklyCostLimitUsdMicros: plan.weeklyCostLimitUsdMicros,
    monthlyCostLimitUsdMicros: plan.monthlyCostLimitUsdMicros,
    // Legacy request fields: approximate so older apps keep a number.
    dailyRequestLimit: plan.dailyRequestBackstop,
    monthlyRequestLimit: credit(plan.monthlyCostLimitUsdMicros) ?? 0,
  };
}

async function accountPayload(repo: Repo, user: User, plan: PlanConfig, now: Date) {
  const totals = await repo.usageTotals(user.id, now);
  const sub = await repo.getSubscription(user.id);
  const daily = {
    usedUsdMicros: totals.dailyCostMicros,
    limitUsdMicros: plan.dailyCostLimitUsdMicros,
    resetsAt: iso(nextUtcDay(now)),
  };
  const weekly = {
    usedUsdMicros: totals.weeklyCostMicros,
    limitUsdMicros: plan.weeklyCostLimitUsdMicros,
    resetsAt: iso(nextUtcWeek(now)),
  };
  const monthly = {
    usedUsdMicros: totals.monthlyCostMicros,
    limitUsdMicros: plan.monthlyCostLimitUsdMicros,
    resetsAt: iso(nextUtcMonth(now)),
  };
  return {
    user: { id: user.id, email: user.email, name: user.displayName },
    plan: {
      id: plan.id,
      status: sub?.status ?? "active",
      interval: sub?.interval ?? null,
      renewsAt: sub?.currentPeriodEnd ? iso(sub.currentPeriodEnd) : null,
    },
    usage: {
      daily,
      weekly,
      monthly,
      // Legacy fields for apps that have not updated yet.
      dailyRequests: totals.dailyRequests,
      dailyLimit: plan.dailyRequestBackstop,
      monthlyRequests: totals.monthlyRequests,
      monthlyLimit: Math.ceil(plan.monthlyCostLimitUsdMicros / 10_000),
      monthlyCostUsdMicros: totals.monthlyCostMicros,
      monthlyCostLimitUsdMicros: plan.monthlyCostLimitUsdMicros,
      resetsDailyAt: daily.resetsAt,
      resetsMonthlyAt: monthly.resetsAt,
    },
  };
}

function nextUtcDay(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + 1));
}

function nextUtcWeek(now: Date): Date {
  const day = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  const weekday = day.getUTCDay();
  const sinceMonday = (weekday + 6) % 7;
  const monday = new Date(day.getTime() - sinceMonday * 24 * 60 * 60 * 1000);
  return new Date(monday.getTime() + 7 * 24 * 60 * 60 * 1000);
}

function nextUtcMonth(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1));
}

/**
 * /health/ready is public, and each check is a database round trip (~600 ms through Hyperdrive). The finished answer is
 * reused by every request in the next 10 seconds on this isolate (ronda 2, B4). Only the plain result is kept, never a
 * pending promise: Workers must not hand one request's I/O to another.
 */
const READY_CACHE_MS = 10_000;
type ReadyResult = { ok: true; ms: number } | { ok: false; message: string };
let lastReady: { at: number; result: ReadyResult } | null = null;

export function checkReady(ping: () => Promise<void>, now = Date.now()): { check: Promise<ReadyResult>; fresh: boolean } {
  if (lastReady && now - lastReady.at >= 0 && now - lastReady.at < READY_CACHE_MS) return { check: Promise.resolve(lastReady.result), fresh: false };
  const check = ping().then(
    (): ReadyResult => ({ ok: true, ms: Date.now() - now }),
    (error: unknown): ReadyResult => ({ ok: false, message: error instanceof Error ? error.message : "unknown" }),
  );
  return {
    check: check.then((result) => {
      lastReady = { at: now, result };
      return result;
    }),
    fresh: true,
  };
}

export function resetReadyCache(): void {
  lastReady = null;
}

/**
 * On every answer of the Worker (the API and the HTML it serves): no sniffing, no framing, no referrer beyond the
 * origin, and HSTS over HTTPS. JSON answers also get a CSP that allows nothing to load.
 */
export function applySecurityHeaders(headers: Headers, requestUrl: string): void {
  headers.set("x-content-type-options", "nosniff");
  headers.set("x-frame-options", "DENY");
  headers.set("referrer-policy", "strict-origin-when-cross-origin");
  if (requestUrl.startsWith("https://")) headers.set("strict-transport-security", "max-age=31536000; includeSubDomains");
  const type = headers.get("content-type") ?? "";
  if (!headers.has("content-security-policy") && !type.includes("text/html")) {
    headers.set("content-security-policy", "default-src 'none'; frame-ancestors 'none'");
  }
}

export function effectivePlan(sub: Subscription | null, plans: Record<PlanId, PlanConfig>, now: Date): PlanConfig {
  if (!sub || sub.plan === "free") return plans.free;
  const paid = plans[sub.plan] ?? plans.plus;
  // "active" stays paid between renewals only for a real Paddle subscription, which Paddle itself ends with a
  // later event. Anything else (comped time, past_due, a row without a subscription id) needs a running period.
  if ((sub.status === "active" || sub.status === "trialing") && sub.paddleSubscriptionId) return paid;
  if (sub.currentPeriodEnd && sub.currentPeriodEnd > now) return paid;
  return plans.free;
}

/** The signed-in account and its Plus subscription, or the refusal. Free time given by an admin has nothing to change. */
async function openUpgrade(c: AuthContext) {
  const opened = await openAccount(c);
  if (opened instanceof Response) return opened;
  const sub = await opened.repo.getSubscription(opened.user.id);
  if (opened.plan.id === "pro") return refuseUpgrade(c, "already_pro");
  if (opened.plan.id !== "plus" || sub?.status !== "active" || !sub.paddleSubscriptionId) return refuseUpgrade(c, "not_upgradable");
  const limit = await postGate(c.env, `upgrade:${opened.user.id}`, "/rate", { limit: 20, windowMs: 60 * 60 * 1000 });
  if (!limit.ok) return fail(c, 429, "rate_limited", "Too many attempts. Try again in an hour.");
  return { repo: opened.repo, user: opened.user, subscriptionId: sub.paddleSubscriptionId };
}

function refuseUpgrade(c: AuthContext, reason: UpgradeFailure): Response {
  switch (reason) {
    case "not_configured":
      return fail(c, 503, "payments_not_configured", "Paddle isn’t configured yet.");
    case "already_pro":
      return fail(c, 409, "already_pro", "You already have Pro.");
    case "not_upgradable":
      return fail(c, 409, "not_upgradable", "There’s no active Plus subscription to change.");
    case "amount_changed":
      return fail(c, 409, "amount_changed", "The amount changed. Check it again.");
    case "declined":
      return fail(c, 402, "payment_declined", "The payment was declined. You’re still on Plus.");
    case "unconfirmed":
      return fail(c, 502, "upgrade_unconfirmed", "We couldn’t confirm the change. Reload before trying again.");
    default:
      return fail(c, 502, "upgrade_failed", "We couldn’t change your plan. Nothing was charged.");
  }
}

export async function openAccount(c: AuthContext) {
  const secret = requireSecret(c.env);
  if (secret instanceof Response) return secret;
  const auth = await readAuth(c, secret);
  if (auth instanceof Response) return auth;
  if (c.req.method !== "GET" && c.req.method !== "HEAD") {
    const blocked = enforceCsrf(c, auth);
    if (blocked) return blocked;
  }
  const repo = repoFor(c.env);
  const user = await repo.findUserById(auth.userId);
  if (!user) return fail(c, 401, "unauthorized", "Sign in again.");
  const config = loadConfig(c.env);
  const plan = effectivePlan(await repo.getSubscription(user.id), config.plans, new Date());
  return {
    repo,
    user,
    plan,
    userId: user.id,
    deviceId: auth.viaCookie ? null : auth.deviceId,
    webSessionStartedAt: auth.viaCookie ? auth.startedAt : null,
  };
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
    user: { id: user.id, email: user.email, name: user.displayName },
  };
}

type AuthContext = Context<{ Bindings: Env }>;

type Principal =
  | { userId: string; deviceId: string; viaCookie: false }
  | { userId: string; viaCookie: true; csrf: string; sessionId: string; startedAt: Date };

async function readAuth(c: AuthContext, secret: string): Promise<Principal | Response> {
  const header = c.req.header("authorization") ?? "";
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (match) {
    const claims = await verifyAccessToken(match[1], secret);
    if (!claims) return fail(c, 401, "unauthorized", "Sign in again.");
    // A revoked device's access token stops working before it expires.
    if (claims.did && !(await repoFor(c.env).isDeviceActive(claims.did))) return fail(c, 401, "unauthorized", "Sign in again.");
    return { userId: claims.sub, deviceId: claims.did, viaCookie: false };
  }
  const raw = readCookie(c.req.header("cookie"), "ll_session");
  if (!raw) return fail(c, 401, "unauthorized", "Sign in again.");
  const session = await repoFor(c.env).findWebSessionByHash(await sha256Hex(`${secret}:web:${raw}`));
  if (!session || session.revokedAt || session.expiresAt <= new Date()) return fail(c, 401, "unauthorized", "Sign in again.");
  return { userId: session.userId, viaCookie: true, csrf: session.csrfToken, sessionId: session.id, startedAt: session.createdAt };
}

function enforceCsrf(c: AuthContext, auth: Principal): Response | null {
  if (!auth.viaCookie) return null;
  const header = c.req.header("x-csrf-token") ?? "";
  if (!header || !safeEqual(header, auth.csrf)) return fail(c, 403, "csrf", "Refresh the page and try again.");
  return null;
}

function setCookies(c: AuthContext, cookies: string[]) {
  for (const cookie of cookies) c.header("Set-Cookie", cookie, { append: true });
}

// Each step of a sign-in has its own bucket, so one person signing in (start, verify, app token) doesn't spend
// three attempts of one bucket, and a classroom behind one IP can still sign in.
type AuthStep = "oauth" | "identity" | "web-verify" | "app-token";

async function limitAuth(c: AuthContext, step: AuthStep): Promise<Response | null> {
  const config = loadConfig(c.env);
  const ip = c.req.header("cf-connecting-ip") ?? "local";
  const limit = await postGate(c.env, `${step}-ip:${ip}`, "/rate", { limit: config.authIpPerHour, windowMs: 60 * 60 * 1000 });
  // The window is an hour: the message says so rather than "a minute".
  if (!limit.ok) return fail(c, 429, "rate_limited", "Too many sign-in attempts. Try again in an hour.");
  return null;
}

async function startProvider(c: AuthContext, provider: "apple" | "google") {
  const secret = requireSecret(c.env);
  if (secret instanceof Response) return secret;
  const url = new URL(c.req.url);
  const limited = await limitAuth(c, "oauth");
  if (limited) {
    // A browser that follows the button lands back on the sign-in page with a message, not on raw JSON.
    if ((c.req.header("accept") ?? "").includes("text/html")) {
      // Keep the app hand-off, so the next try from that page still opens the app.
      const back = new URLSearchParams();
      for (const key of ["next", "code_challenge", "app_state", "redirect_uri"]) {
        const value = url.searchParams.get(key);
        if (value) back.set(key, value);
      }
      back.set("error", "rate_limited");
      back.set("provider", provider);
      return c.redirect(`${loginPath(url.searchParams.get("lang"))}?${back.toString()}`, 302);
    }
    return limited;
  }
  const result = await beginOAuth(
    c.env,
    repoFor(c.env),
    provider,
    {
      lang: url.searchParams.get("lang"),
      next: url.searchParams.get("next"),
      codeChallenge: url.searchParams.get("code_challenge"),
      appState: url.searchParams.get("app_state"),
      redirectUri: url.searchParams.get("redirect_uri"),
      promo: url.searchParams.get("promo"),
    },
    c.req.url,
    new Date(),
  );
  if (!result.ok) {
    if ((c.req.header("accept") ?? "").includes("text/html")) return c.redirect(result.location, 302);
    return fail(c, result.status, result.code, result.message);
  }
  return c.redirect(result.url, 302);
}

function browserResult(c: AuthContext, result: { ok: true; location: string; session: { secret: string; csrf: string } } | { ok: false; location: string }) {
  if (!result.ok) return c.redirect(result.location, 302);
  setCookies(c, sessionCookies(result.session.secret, result.session.csrf, cookieSecure(c.env, c.req.url)));
  return c.redirect(result.location, 302);
}

async function postedIdentity(c: AuthContext, provider: "apple" | "google") {
  const configured = provider === "apple" ? appleConfigured(c.env) : googleConfigured(c.env);
  if (!configured) {
    const label = provider === "apple" ? "Sign in with Apple" : "Sign in with Google";
    return fail(c, 501, "not_configured", `${label} is not configured.`);
  }
  const secret = requireSecret(c.env);
  if (secret instanceof Response) return secret;
  const limited = await limitAuth(c, "identity");
  if (limited) return limited;
  const body = await readJson(c);
  const token = typeof body.identityToken === "string" ? body.identityToken : typeof body.idToken === "string" ? body.idToken : "";
  const nonce = typeof body.nonce === "string" ? body.nonce : "";
  if (!token || !nonce) return fail(c, 400, "bad_token", "That sign-in didn’t work. Try again.");
  const handoff = readHandoff(
    {
      codeChallenge: body.codeChallenge ?? body.code_challenge,
      appState: body.appState ?? body.app_state,
      redirectUri: body.redirectUri ?? body.redirect_uri,
    },
    c.env,
  );
  if (!handoff) return fail(c, 400, "bad_request", "That sign-in link didn’t work. Try again.");
  const result = await acceptPostedIdentity(
    c.env,
    repoFor(c.env),
    provider,
    token,
    nonce,
    postedName(body.name),
    typeof body.deviceName === "string" ? body.deviceName : "Mac",
    handoff,
    new Date(),
  );
  if (!result.ok) return fail(c, result.status, result.code, result.message);
  return c.json({ ...result.tokens, redirect: result.redirect });
}

async function readForm(c: AuthContext): Promise<Record<string, string>> {
  try {
    return Object.fromEntries(new URLSearchParams(await c.req.text()));
  } catch {
    return {};
  }
}

function requireSecret(env: Env): string | Response {
  if (!env.AUTH_SECRET) {
    return Response.json({ error: { code: "misconfigured", message: "Auth is not configured." } }, { status: 500 });
  }
  return env.AUTH_SECRET;
}

/**
 * A JSON body is only read when the request says it is JSON (ronda 2, B10). A browser sends a cross-site form or a
 * text/plain fetch without asking first (no CORS preflight), so without this a page elsewhere could post a login
 * body and sign the visitor into an attacker's account. application/json needs a preflight, which other sites fail.
 */
export function isJsonContentType(header: string | undefined): boolean {
  const type = (header ?? "").split(";")[0].trim().toLowerCase();
  return type === "application/json" || /^application\/[a-z0-9.+-]+\+json$/.test(type);
}

async function readJson(c: { req: { json: () => Promise<unknown>; header: (name: string) => string | undefined } }): Promise<Record<string, unknown>> {
  if (!isJsonContentType(c.req.header("content-type"))) return {};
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

/** What the site needs to open Paddle.js. The client token is public by design. */
function paddleClient(env: Env) {
  return { environment: isSandboxPaddle(env) ? "sandbox" : "production", clientToken: env.PADDLE_CLIENT_TOKEN || null };
}
