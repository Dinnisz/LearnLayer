import type { Context, Hono } from "hono";
import { postGate } from "./gate";
import { log } from "./log";
import type { Env } from "./types";

type Ctx = Context<{ Bindings: Env }>;

interface Helpers {
  fail: (c: Ctx, status: number, code: string, message: string) => Response;
  readJson: (c: Ctx) => Promise<Record<string, unknown>>;
}

/** Longest message and stack kept, after cleaning. */
export const MAX_MESSAGE = 300;
export const MAX_STACK = 1500;
const TAG = /^[A-Za-z0-9 ._:/+-]{1,40}$/;

/**
 * Removes what could point at a person or at what they study: email addresses, the query and fragment of a URL,
 * local file paths (they hold the user name) and long runs of digits. The app already sends no question text; this
 * is the second line, for an error message that quotes something it shouldn't.
 */
export function scrub(text: string, max: number): string {
  return text
    .replace(/[^\s@]+@[^\s@]+\.[^\s@]+/g, "<email>")
    .replace(/(https?:\/\/[^\s?#"')]+)[?#][^\s"')]*/g, "$1")
    .replace(/(?:[A-Za-z]:\\|\/)(?:Users|home|Documents and Settings)[\\/][^\s"')]+/gi, "<path>")
    .replace(/\d{6,}/g, "<n>")
    .slice(0, max);
}

function tag(value: unknown): string | null {
  return typeof value === "string" && TAG.test(value.trim()) ? value.trim() : null;
}

/**
 * Error reports from the desktop app (uncaught errors in its windows). No account is needed: an error can happen
 * before sign-in. Each report is one log line at level "error", which Workers Logs keeps and can alert on; nothing
 * is written to the database.
 */
export function registerClientErrorRoutes(app: Hono<{ Bindings: Env }>, h: Helpers): void {
  app.post("/v1/client-errors", async (c) => {
    const ip = c.req.header("cf-connecting-ip") ?? "local";
    const limit = await postGate(c.env, `client-errors-ip:${ip}`, "/rate", { limit: 30, windowMs: 60 * 60 * 1000 });
    if (!limit.ok) return h.fail(c, 429, "rate_limited", "Too many reports. Try again in an hour.");
    const body = await h.readJson(c);
    const message = typeof body.message === "string" ? scrub(body.message, MAX_MESSAGE) : "";
    if (!message.trim()) return h.fail(c, 400, "empty", "The report has no message.");
    const stack = typeof body.stack === "string" ? scrub(body.stack, MAX_STACK) : null;
    log(
      "client.error",
      {
        message,
        stack,
        kind: tag(body.kind),
        window: tag(body.window),
        version: tag(body.version),
        platform: tag(body.platform),
      },
      "error",
    );
    return c.json({ ok: true });
  });
}
