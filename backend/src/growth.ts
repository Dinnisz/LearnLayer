import type { Context, Hono } from "hono";
import { randomId } from "./crypto";
import { postGate } from "./gate";
import { log } from "./log";
import { repoFor } from "./db/repo";
import type { Env, Repo, User } from "./types";

type Ctx = Context<{ Bindings: Env }>;
type Opened = { repo: Repo; user: User; userId: string; deviceId: string | null };

interface Helpers {
  openAccount: (c: Ctx) => Promise<Opened | Response>;
  fail: (c: Ctx, status: number, code: string, message: string) => Response;
  readJson: (c: Ctx) => Promise<Record<string, unknown>>;
}

const MAX_FEEDBACK = 4000;
const TAG = /^[a-z0-9_.:-]{1,40}$/i;

const CODE = /^[A-Z0-9]{3,24}$/;

/** Influencer codes are case-insensitive: "ana20", " Ana20 " and "ANA20" are the same code. */
export function normalizeCode(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const code = value.trim().toUpperCase();
  return CODE.test(code) ? code : null;
}

/** Counts a new account for the influencer code its visitor came with. Never gets in the way of the sign-in. */
export async function countSignup(repo: Repo, code: unknown, now: Date): Promise<void> {
  const normalized = normalizeCode(code);
  if (!normalized) return;
  try {
    await repo.countPromoSignup(normalized, now);
  } catch (error) {
    log("promo.signup_failed", { code: normalized, reason: error instanceof Error ? error.name : "unknown" });
  }
}

function tag(value: unknown): string | null {
  return typeof value === "string" && TAG.test(value.trim()) ? value.trim() : null;
}

/** Public growth endpoints: join the waitlist, and send feedback from the app or the site. */
export function registerGrowthRoutes(app: Hono<{ Bindings: Env }>, h: Helpers): void {
  app.post("/v1/waitlist", async (c) => {
    const ip = c.req.header("cf-connecting-ip") ?? "local";
    const limit = await postGate(c.env, `waitlist-ip:${ip}`, "/rate", { limit: 10, windowMs: 60 * 60 * 1000 });
    if (!limit.ok) return h.fail(c, 429, "rate_limited", "Too many attempts. Try again in an hour.");
    const body = await h.readJson(c);
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return h.fail(c, 400, "bad_email", "Enter the email address you want to use.");
    const result = await repoFor(c.env).addToWaitlist({
      id: randomId(),
      email,
      source: tag(body.source),
      locale: body.locale === "pt" || body.locale === "en" ? body.locale : null,
      createdAt: new Date(),
    });
    log("waitlist.joined", { new: result === "added" });
    // Same answer either way, so the form can't be used to learn who is already on the list.
    return c.json({ ok: true });
  });

  // Lets the site show "20% off for 3 months" before checkout. Rate-limited so codes can't be guessed in bulk.
  app.get("/v1/promo/:code", async (c) => {
    const ip = c.req.header("cf-connecting-ip") ?? "local";
    const limit = await postGate(c.env, `promo-ip:${ip}`, "/rate", { limit: 30, windowMs: 60 * 60 * 1000 });
    if (!limit.ok) return h.fail(c, 429, "rate_limited", "Too many attempts. Try again in an hour.");
    const code = normalizeCode(c.req.param("code"));
    const promo = code ? await repoFor(c.env).findPromoCode(code) : null;
    if (!promo?.active) return h.fail(c, 404, "bad_code", "That code isn't valid.");
    return c.json({ code: promo.code, percent: promo.percent, months: promo.months });
  });

  app.post("/v1/feedback", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const limit = await postGate(c.env, `feedback:${opened.userId}`, "/rate", { limit: 20, windowMs: 60 * 60 * 1000 });
    if (!limit.ok) return h.fail(c, 429, "rate_limited", "Too many messages. Try again in an hour.");
    const body = await h.readJson(c);
    const message = typeof body.message === "string" ? body.message.trim() : "";
    if (!message) return h.fail(c, 400, "empty", "Write a message first.");
    if (message.length > MAX_FEEDBACK) return h.fail(c, 413, "too_large", "That message is too long.");
    const rating = typeof body.rating === "number" && Number.isInteger(body.rating) && body.rating >= 1 && body.rating <= 5 ? body.rating : null;
    await opened.repo.insertFeedback({ id: randomId(), userId: opened.userId, message, rating, context: tag(body.context), createdAt: new Date() });
    log("feedback.received", { userId: opened.userId, rating });
    return c.json({ ok: true });
  });
}
