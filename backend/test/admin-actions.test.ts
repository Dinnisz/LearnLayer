import { env, fetchMock, SELF } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { ADMIN_SESSION_MAX_MS, addUtcMonths, adminSessionFresh } from "../src/admin";
import { sha256Hex, signPaddle } from "../src/crypto";
import { repoFor } from "../src/db/repo";
import type { Env } from "../src/types";

const secret = "test-secret-test-secret-test-secret";
const testHeaders = { "x-test-token": secret, "content-type": "application/json" };
const base = "https://learnlayer.test";
const ADMIN = "boss@example.com";

beforeAll(() => {
  fetchMock.activate();
  fetchMock.disableNetConnect();
  fetchMock
    .get("https://openrouter.ai")
    .intercept({ path: "/api/v1/chat/completions", method: "POST" })
    .reply(200, JSON.stringify({ choices: [{ message: { content: "ok" } }], usage: { prompt_tokens: 1, completion_tokens: 1, cost: 0.002 } }), {
      headers: { "content-type": "application/json" },
    })
    .persist();
});

afterAll(() => fetchMock.deactivate());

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

function chat(token: string): Promise<Response> {
  return SELF.fetch(`${base}/v1/chat/completions`, {
    method: "POST",
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [{ role: "user", content: "ping" }] }),
  });
}

async function plan(token: string): Promise<string> {
  const me = await SELF.fetch(`${base}/v1/me`, { headers: { authorization: `Bearer ${token}` } });
  return (await me.json<{ plan: { id: string } }>()).plan.id;
}

describe("free months", () => {
  it("gives a paid plan until a date, stacks, ends, and is audited", async () => {
    const admin = await webSignIn(ADMIN);
    const student = await appSignIn("gift@example.com");
    expect((await asAdmin(admin, `/v1/admin/users/${student.user.id}/comp`, { plan: "plus", months: 0 })).status).toBe(400);
    const first = await asAdmin(admin, `/v1/admin/users/${student.user.id}/comp`, { plan: "plus", months: 2 });
    expect(first.status).toBe(200);
    const { until } = await first.json<{ until: string }>();
    expect(await plan(student.accessToken)).toBe("plus");

    const again = await asAdmin(admin, `/v1/admin/users/${student.user.id}/comp`, { plan: "plus", months: 1 });
    expect(new Date((await again.json<{ until: string }>()).until).getTime()).toBe(addUtcMonths(new Date(until), 1).getTime());

    // Comped accounts are not counted as paying, and add nothing to MRR.
    const dashboard = await (await asAdmin(admin, "/v1/admin/dashboard")).json<{ subscriptions: { payingTotal: number; comped: number }; revenue: { mrrGrossCents: number } }>();
    expect(dashboard.subscriptions).toMatchObject({ payingTotal: 0, comped: 1 });
    expect(dashboard.revenue.mrrGrossCents).toBe(0);

    expect((await asAdmin(admin, `/v1/admin/users/${student.user.id}/comp/end`, {})).status).toBe(200);
    expect(await plan(student.accessToken)).toBe("free");

    const detail = await (await asAdmin(admin, `/v1/admin/users/${student.user.id}`)).json<{ actions: Array<{ action: string }> }>();
    expect(detail.actions.map((a) => a.action)).toEqual(["comp_end", "comp", "comp"]);
  });

  it("refuses free months while Paddle bills the account", async () => {
    const admin = await webSignIn(ADMIN);
    const payer = await appSignIn("payer@example.com");
    const raw = JSON.stringify({
      event_id: "evt_comp_paid",
      event_type: "subscription.activated",
      data: {
        id: "sub_paid", status: "active", customer_id: "ctm_paid", custom_data: { user_id: payer.user.id },
        items: [{ price: { id: "pri_plus_test" } }], billing_cycle: { interval: "month" }, current_billing_period: { ends_at: new Date(Date.now() + 86400000 * 20).toISOString() },
      },
    });
    const signature = await signPaddle(raw, "test-webhook-secret", Math.floor(Date.now() / 1000));
    await SELF.fetch(`${base}/v1/paddle/webhook`, { method: "POST", headers: { "content-type": "application/json", "paddle-signature": signature }, body: raw });
    const refused = await asAdmin(admin, `/v1/admin/users/${payer.user.id}/comp`, { plan: "pro", months: 1 });
    expect(refused.status).toBe(409);
    expect(await refused.json()).toMatchObject({ error: { code: "paid_subscription" } });
  });

  it("adds months on the same day, clamped to short months", () => {
    expect(addUtcMonths(new Date("2026-01-31T10:00:00Z"), 1).toISOString()).toBe("2026-02-28T10:00:00.000Z");
    expect(addUtcMonths(new Date("2026-11-15T03:00:00Z"), 2).toISOString()).toBe("2027-01-15T03:00:00.000Z");
  });
});

describe("quota reset", () => {
  it("lets a capped user ask again, without hiding the cost from reports", async () => {
    const admin = await webSignIn(ADMIN);
    const student = await appSignIn("capped@example.com");
    // Test bindings cap Free at 4800 micros a month; a call costs 2000 and reserves a larger estimate first.
    expect((await chat(student.accessToken)).status).toBe(200);
    expect((await chat(student.accessToken)).status).toBe(402);

    const reset = await asAdmin(admin, `/v1/admin/users/${student.user.id}/reset-quota`, {});
    expect(reset.status).toBe(200);
    expect((await reset.json<{ usage: { monthlyCostMicros: number } }>()).usage.monthlyCostMicros).toBe(0);
    expect((await chat(student.accessToken)).status).toBe(200);

    const dashboard = await (await asAdmin(admin, "/v1/admin/dashboard")).json<{ costs: { windowCostUsdMicros: number } }>();
    expect(dashboard.costs.windowCostUsdMicros).toBe(4000);
  });
});

describe("refund and delete", () => {
  it("explains why a refund can't run, and audits nothing when it fails", async () => {
    const admin = await webSignIn(ADMIN);
    const student = await appSignIn("norefund@example.com");
    const refused = await asAdmin(admin, `/v1/admin/users/${student.user.id}/refund`, {});
    expect(refused.status).toBe(409);
    expect(await refused.json()).toMatchObject({ error: { code: "refund_no_subscription" } });
    const actions = await (await asAdmin(admin, "/v1/admin/actions")).json<{ actions: unknown[] }>();
    expect(actions.actions).toHaveLength(0);
  });

  it("erases an account only when its email is typed, and keeps an audit row without the address", async () => {
    const admin = await webSignIn(ADMIN);
    const student = await appSignIn("erase.me@example.com");
    expect((await asAdmin(admin, `/v1/admin/users/${student.user.id}/delete`, { confirm: "wrong@example.com" })).status).toBe(400);
    const done = await asAdmin(admin, `/v1/admin/users/${student.user.id}/delete`, { confirm: "Erase.Me@example.com" });
    expect(done.status).toBe(200);
    expect((await asAdmin(admin, `/v1/admin/users/${student.user.id}`)).status).toBe(404);
    const actions = await (await asAdmin(admin, "/v1/admin/actions")).json<{ actions: Array<{ action: string; targetEmail: string | null; adminEmail: string | null; detail: Record<string, unknown> }> }>();
    expect(actions.actions[0]).toMatchObject({ action: "delete_account", targetEmail: null, adminEmail: ADMIN, detail: { domain: "example.com" } });
    expect(JSON.stringify(actions.actions[0])).not.toContain("erase.me");
  });

  it("is closed to non-admins and needs CSRF", async () => {
    const student = await webSignIn("nosy@example.com");
    const target = await appSignIn("target@example.com");
    expect((await asAdmin(student, `/v1/admin/users/${target.user.id}/reset-quota`, {})).status).toBe(404);
    const admin = await webSignIn(ADMIN);
    const noCsrf = await SELF.fetch(`${base}/v1/admin/users/${target.user.id}/reset-quota`, {
      method: "POST",
      headers: { cookie: admin.cookie, "content-type": "application/json" },
      body: "{}",
    });
    expect(noCsrf.status).toBe(403);
  });
});

describe("cost alerts", () => {
  it("emails the admins once per period when spend passes the thresholds", async () => {
    const student = await appSignIn("spender@example.com");
    // Test bindings: daily alert at 3000 micros, hourly at 100000.
    expect((await chat(student.accessToken)).status).toBe(200);
    const quiet = await (await SELF.fetch(`${base}/v1/test/alerts`, { method: "POST", headers: testHeaders })).json<{ fired: unknown[] }>();
    expect(quiet.fired).toEqual([]);
    await webSignIn(ADMIN); // any request in between is fine
    const reset = await appSignIn("spender2@example.com");
    expect((await chat(reset.accessToken)).status).toBe(200);
    const loud = await (await SELF.fetch(`${base}/v1/test/alerts`, { method: "POST", headers: testHeaders })).json<{ fired: Array<{ kind: string; totalMicros: number }>; outbox: Array<{ to: string[]; subject: string }> }>();
    expect(loud.fired).toEqual([{ kind: "daily", totalMicros: 4000, thresholdMicros: 3000 }]);
    expect(loud.outbox).toEqual([expect.objectContaining({ to: [ADMIN], subject: expect.stringContaining("Gasto de hoje") })]);
    const repeat = await (await SELF.fetch(`${base}/v1/test/alerts`, { method: "POST", headers: testHeaders })).json<{ fired: unknown[]; outbox: unknown[] }>();
    expect(repeat.fired).toEqual([]);
    expect(repeat.outbox).toHaveLength(1);
  });

  it("sends a test email from the panel", async () => {
    const admin = await webSignIn(ADMIN);
    expect((await asAdmin(admin, "/v1/admin/alerts/test", {})).status).toBe(200);
    const status = await (await asAdmin(admin, "/v1/admin/status")).json<{ emailAlerts: { configured: boolean; dailyCostMicros: number } }>();
    expect(status.emailAlerts).toMatchObject({ configured: true, dailyCostMicros: 3000 });
  });
});

describe("admin session age (ronda 2, M7)", () => {
  it("opens the panel only for a site sign-in from the last 12 hours", async () => {
    const admin = await webSignIn(ADMIN);
    expect((await SELF.fetch(`${base}/v1/admin/me`, { headers: { cookie: admin.cookie } })).status).toBe(200);

    // Age the same session by 13 hours: the student pages still work, the panel asks for a new sign-in.
    const raw = admin.cookie.split("; ").find((p) => p.startsWith("ll_session="))?.slice("ll_session=".length) ?? "";
    const session = await repoFor(env as unknown as Env).findWebSessionByHash(await sha256Hex(`${secret}:web:${decodeURIComponent(raw)}`));
    expect(session).not.toBeNull();
    session!.createdAt = new Date(Date.now() - 13 * 60 * 60 * 1000);

    const stale = await SELF.fetch(`${base}/v1/admin/me`, { headers: { cookie: admin.cookie } });
    expect(stale.status).toBe(401);
    const write = await asAdmin(admin, `/v1/admin/users/nobody/comp`, { plan: "plus", months: 1 });
    expect(write.status).toBe(401);
    expect((await SELF.fetch(`${base}/v1/me`, { headers: { cookie: admin.cookie } })).status).toBe(200);

    const again = await webSignIn(ADMIN);
    expect((await SELF.fetch(`${base}/v1/admin/me`, { headers: { cookie: again.cookie } })).status).toBe(200);
  });

  it("treats a missing, future or invalid start as not fresh", () => {
    const now = new Date("2026-12-05T12:00:00Z");
    expect(adminSessionFresh(new Date(now.getTime() - ADMIN_SESSION_MAX_MS), now)).toBe(true);
    expect(adminSessionFresh(new Date(now.getTime() - ADMIN_SESSION_MAX_MS - 1), now)).toBe(false);
    expect(adminSessionFresh(null, now)).toBe(false);
    expect(adminSessionFresh(new Date("nope"), now)).toBe(false);
    expect(adminSessionFresh(new Date(now.getTime() + 60_000), now)).toBe(false);
  });
});
