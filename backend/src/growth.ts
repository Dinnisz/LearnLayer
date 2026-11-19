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
