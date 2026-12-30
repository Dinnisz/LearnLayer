import type { Context, Hono } from "hono";
import { randomId } from "./crypto";
import { postGate } from "./gate";
import { log } from "./log";
import type { Env, Repo, ReportKind, User } from "./types";

type Ctx = Context<{ Bindings: Env }>;
type Opened = { repo: Repo; user: User; userId: string; deviceId: string | null };

interface Helpers {
  openAccount: (c: Ctx) => Promise<Opened | Response>;
  fail: (c: Ctx, status: number, code: string, message: string) => Response;
  readJson: (c: Ctx) => Promise<Record<string, unknown>>;
}

/** What can be wrong, as the app's menu lists it. Keep in step with app/core/support/report.ts and migration 0010. */
export const REPORT_KINDS: readonly ReportKind[] = ["wrong_answer", "misread", "unclear", "figure", "inappropriate", "other"];

export const MAX_DETAILS = 2000;
export const MAX_QUESTION = 8000;
export const MAX_SOLUTION = 16000;
const TAG = /^[A-Za-z0-9 ._:/+-]{1,40}$/;

const clean = (value: unknown): string => (typeof value === "string" ? value.replaceAll("\u0000", "").trim() : "");

const tag = (value: unknown): string | null => {
  const text = clean(value);
  return TAG.test(text) ? text : null;
};

/** A problem the student reports in an explanation, read in the admin panel. Only signed in, only when they press Send. */
export function registerReportRoutes(app: Hono<{ Bindings: Env }>, h: Helpers): void {
  app.post("/v1/reports", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const limit = await postGate(c.env, `reports:${opened.userId}`, "/rate", { limit: 20, windowMs: 60 * 60 * 1000 });
    if (!limit.ok) return h.fail(c, 429, "rate_limited", "Too many reports. Try again in an hour.");
    const body = await h.readJson(c);
    const kind = REPORT_KINDS.find((known) => known === body.kind);
    const question = clean(body.question);
    if (!kind || !question) return h.fail(c, 400, "bad_request", "Choose what is wrong.");
    const details = clean(body.details);
    if (details.length > MAX_DETAILS) return h.fail(c, 413, "too_large", "That message is too long.");
    const id = randomId();
    await opened.repo.insertReport({
      id,
      userId: opened.userId,
      kind,
      details: details || null,
      // Cut rather than refused: the student can't shorten the exercise.
      question: question.slice(0, MAX_QUESTION),
      solution: clean(body.solution).slice(0, MAX_SOLUTION),
      subject: clean(body.subject).slice(0, 80) || null,
      version: tag(body.version),
      platform: tag(body.platform),
      createdAt: new Date(),
      resolvedAt: null,
    });
    // The kind only: neither the exercise nor the student's words go to the logs.
    log("report.received", { userId: opened.userId, kind });
    return c.json({ ok: true });
  });
}
