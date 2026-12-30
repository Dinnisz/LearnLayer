import { env, SELF } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { repoFor } from "../src/db/repo";
import { MAX_DETAILS, MAX_QUESTION } from "../src/reports";
import type { Env } from "../src/types";

const secret = "test-secret-test-secret-test-secret";
const testHeaders = { "x-test-token": secret, "content-type": "application/json" };
const base = "https://learnlayer.test";
const ADMIN = "boss@example.com";

beforeEach(async () => {
  const response = await SELF.fetch(`${base}/v1/test/reset`, { method: "POST", headers: testHeaders });
  expect(response.status).toBe(200);
});

async function code(email: string): Promise<string> {
  await SELF.fetch(`${base}/v1/auth/email/start`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ email }) });
  const mailbox = await SELF.fetch(`${base}/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
  return (await mailbox.json<{ code: string }>()).code;
}

async function webSignIn(email: string): Promise<{ cookie: string; csrf: string }> {
  const verified = await SELF.fetch(`${base}/v1/auth/web/email/verify`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code: await code(email) }),
  });
  const cookie = (verified.headers.getSetCookie?.() ?? []).map((c) => c.split(";")[0]).join("; ");
  const csrf = decodeURIComponent(cookie.split("; ").find((p) => p.startsWith("ll_csrf="))?.slice(8) ?? "");
  return { cookie, csrf };
}

async function appSignIn(email: string): Promise<{ accessToken: string; user: { id: string } }> {
  const verified = await SELF.fetch(`${base}/v1/auth/email/verify`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code: await code(email), deviceName: "Test Mac" }),
  });
  return verified.json();
}

function asAdmin(session: { cookie: string; csrf: string }, path: string, body?: unknown): Promise<Response> {
  return SELF.fetch(`${base}${path}`, {
    method: body === undefined ? "GET" : "POST",
    headers: { cookie: session.cookie, "x-csrf-token": session.csrf, "content-type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

const report = {
  kind: "wrong_answer",
  details: "O sinal está trocado",
  question: "Calcula 2 − 5.",
  solution: "Resposta: 3",
  subject: "Matemática",
  version: "0.1.4",
  platform: "windows",
};

function send(token: string | null, body: unknown): Promise<Response> {
  return SELF.fetch(`${base}/v1/reports`, {
    method: "POST",
    headers: { "content-type": "application/json", ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: JSON.stringify(body),
  });
}

type Listed = { open: number; reports: Array<Record<string, unknown> & { id: string }> };
const list = async (session: { cookie: string; csrf: string }, resolved = false) =>
  (await asAdmin(session, `/v1/admin/reports${resolved ? "?resolved=1" : ""}`)).json<Listed>();

describe("reported explanations", () => {
  it("reach the admin panel with the exercise and the solution, and can be resolved and reopened", async () => {
    const student = await appSignIn("ana@example.com");
    expect((await send(student.accessToken, report)).status).toBe(200);
    const admin = await webSignIn(ADMIN);
    const open = await list(admin);
    expect(open.open).toBe(1);
    expect(open.reports[0]).toMatchObject({ ...report, email: "ana@example.com", resolvedAt: null });

    const path = `/v1/admin/reports/${open.reports[0]!.id}/resolved`;
    expect((await asAdmin(admin, path, { resolved: true })).status).toBe(200);
    expect(await list(admin)).toEqual({ open: 0, reports: [] });
    expect((await list(admin, true)).reports).toHaveLength(1);
    expect((await asAdmin(admin, path, { resolved: false })).status).toBe(200);
    expect((await list(admin)).open).toBe(1);
    expect((await asAdmin(admin, "/v1/admin/reports/nope/resolved", { resolved: true })).status).toBe(404);
  });

  it("are only for signed-in students to send and for admins to read", async () => {
    expect((await send(null, report)).status).toBe(401);
    const student = await webSignIn("ana@example.com");
    expect((await asAdmin(student, "/v1/admin/reports")).status).toBe(404);
    expect((await asAdmin(student, "/v1/admin/reports/00000000-0000-4000-8000-000000000001/resolved", { resolved: true })).status).toBe(404);
  });

  it("need a known kind and an exercise, and cut a long exercise", async () => {
    const { accessToken } = await appSignIn("ana@example.com");
    expect((await send(accessToken, { ...report, kind: "nope" })).status).toBe(400);
    expect((await send(accessToken, { ...report, question: " " })).status).toBe(400);
    expect((await send(accessToken, { ...report, details: "a".repeat(MAX_DETAILS + 1) })).status).toBe(413);
    expect((await send(accessToken, { ...report, details: "", question: "x".repeat(MAX_QUESTION + 50) })).status).toBe(200);
    const [stored] = (await repoFor(env as unknown as Env).adminListReports(false, 10)).reports;
    expect(stored?.question).toHaveLength(MAX_QUESTION);
    expect(stored?.details).toBeNull();
  });

  it("are limited to 20 an hour", async () => {
    const { accessToken } = await appSignIn("ana@example.com");
    for (let i = 0; i < 20; i += 1) expect((await send(accessToken, report)).status).toBe(200);
    expect((await send(accessToken, report)).status).toBe(429);
  });
});
