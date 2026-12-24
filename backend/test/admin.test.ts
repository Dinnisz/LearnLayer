import { fetchMock, SELF } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { buildDashboard, monthlyRevenue, type MoneyAssumptions } from "../src/admin";
import { loadConfig } from "../src/config";
import { signPaddle } from "../src/crypto";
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

/** A browser session: the cookie jar and its CSRF token. */
async function webSignIn(email: string): Promise<{ cookie: string; csrf: string }> {
  const verified = await SELF.fetch(`${base}/v1/auth/web/email/verify`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code: await code(email) }),
  });
  expect(verified.status).toBe(200);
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

function asAdmin(session: { cookie: string; csrf: string }, path: string, init: RequestInit = {}): Promise<Response> {
  return SELF.fetch(`${base}${path}`, {
    ...init,
    headers: { cookie: session.cookie, "x-csrf-token": session.csrf, "content-type": "application/json", ...(init.headers ?? {}) },
  });
}

function chat(token: string): Promise<Response> {
  return SELF.fetch(`${base}/v1/chat/completions`, {
    method: "POST",
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [{ role: "user", content: "ping" }] }),
  });
}

async function subscribe(userId: string, plan: "plus" | "pro", eventId: string): Promise<void> {
  const raw = JSON.stringify({
    event_id: eventId,
    event_type: "subscription.activated",
    data: {
      id: `sub_${eventId}`,
      status: "active",
      customer_id: `ctm_${eventId}`,
      custom_data: { user_id: userId },
      items: [{ price: { id: plan === "pro" ? "pri_pro_test" : "pri_plus_test" } }],
      billing_cycle: { interval: "month" },
      current_billing_period: { ends_at: new Date(Date.now() + 20 * 86400000).toISOString() },
    },
  });
  const signature = await signPaddle(raw, "test-webhook-secret", Math.floor(Date.now() / 1000));
  const response = await SELF.fetch(`${base}/v1/paddle/webhook`, {
    method: "POST",
    headers: { "content-type": "application/json", "paddle-signature": signature },
    body: raw,
  });
  expect(response.status).toBe(200);
}

describe("admin access", () => {
  it("is a 404 for anyone who is not a listed admin on the site", async () => {
    expect((await SELF.fetch(`${base}/v1/admin/dashboard`)).status).toBe(404);
    const student = await webSignIn("student@example.com");
    expect((await asAdmin(student, "/v1/admin/dashboard")).status).toBe(404);
    expect((await asAdmin(student, "/v1/admin/maintenance", { method: "POST", body: JSON.stringify({ paused: true }) })).status).toBe(404);
    // The admin's own Mac app token does not open the panel either: only the browser session does.
    const app = await appSignIn(ADMIN);
    const viaToken = await SELF.fetch(`${base}/v1/admin/dashboard`, { headers: { authorization: `Bearer ${app.accessToken}` } });
    expect(viaToken.status).toBe(404);
  });

  it("opens for the listed email and never caches", async () => {
    const admin = await webSignIn(ADMIN);
    const me = await asAdmin(admin, "/v1/admin/me");
    expect(me.status).toBe(200);
    expect(me.headers.get("cache-control")).toBe("no-store");
    expect(await me.json()).toEqual({ email: ADMIN });
  });
});

describe("admin dashboard", () => {
  it("counts users, activity, paying plans and model cost", async () => {
    const admin = await webSignIn(ADMIN);
    const free = await appSignIn("free@example.com");
    const plus = await appSignIn("plus@example.com");
    await subscribe(plus.user.id, "plus", "evt_admin_plus");
    expect((await chat(free.accessToken)).status).toBe(200);
    expect((await chat(plus.accessToken)).status).toBe(200);
    expect((await chat(plus.accessToken)).status).toBe(200);

    const response = await asAdmin(admin, "/v1/admin/dashboard?days=7");
    expect(response.status).toBe(200);
    const body = await response.json<{
      windowDays: number;
      users: { total: number; new7d: number };
      activity: { dau: number; wau: number; requestsInWindow: number };
      subscriptions: { paying: { plus: number; pro: number }; payingTotal: number; conversionPercent: number };
      revenue: { mrrGrossCents: number; mrrNetCents: number };
      costs: {
        windowCostUsdMicros: number;
        byModel: Array<{ model: string; requests: number; costUsdMicros: number; users: number }>;
        byPlan: Array<{ plan: string; members: number; activeUsers: number }>;
        topUsers: Array<{ email: string | null; plan: string; monthCostUsdMicros: number; capPercent: number | null }>;
        spendGuard: { monthTotalUsdMicros: number; capUsdMicros: number };
      };
    }>();
    expect(body.windowDays).toBe(7);
    expect(body.users.total).toBe(3);
    expect(body.users.new7d).toBe(3);
    expect(body.activity).toMatchObject({ dau: 2, wau: 2, requestsInWindow: 3 });
    expect(body.subscriptions.paying).toEqual({ free: 0, plus: 1, pro: 0 });
    expect(body.subscriptions.conversionPercent).toBe(33.3);
    expect(body.revenue.mrrGrossCents).toBe(2300);
    expect(body.costs.windowCostUsdMicros).toBe(6000);
    expect(body.costs.byModel).toEqual([{ model: "anthropic/claude-haiku-5.5", kind: "chat", requests: 3, costUsdMicros: 6000, users: 2 }]);
    expect(body.costs.byPlan.find((p) => p.plan === "plus")).toMatchObject({ members: 1, activeUsers: 1 });
    // The free user spent 2000 of a 4800 micro monthly cap in the test bindings: 41.7%, the closest to their cap.
    expect(body.costs.topUsers[0]).toMatchObject({ email: "free@example.com", plan: "free", monthCostUsdMicros: 2000, capPercent: 41.7 });
    expect(body.costs.spendGuard.monthTotalUsdMicros).toBe(6000);
  });

  it("finds users by email and shows one account", async () => {
    const admin = await webSignIn(ADMIN);
    const student = await appSignIn("ana.silva@example.com");
    await chat(student.accessToken);
    const search = await asAdmin(admin, "/v1/admin/users?q=ANA.S");
    const found = await search.json<{ users: Array<{ id: string; email: string; plan: string }> }>();
    expect(found.users).toEqual([expect.objectContaining({ id: student.user.id, email: "ana.silva@example.com", plan: "free" })]);

    const detail = await asAdmin(admin, `/v1/admin/users/${student.user.id}`);
    expect(detail.status).toBe(200);
    const account = await detail.json<{ plan: string; usage: { monthlyRequests: number; monthlyCostMicros: number }; devices: unknown[]; recent: unknown[] }>();
    expect(account.plan).toBe("free");
    expect(account.usage).toMatchObject({ monthlyRequests: 1, monthlyCostMicros: 2000 });
    expect(account.devices).toHaveLength(1);
    expect(account.recent).toHaveLength(1);
    expect((await asAdmin(admin, "/v1/admin/users/00000000-0000-4000-8000-000000000000")).status).toBe(404);
  });
});

describe("maintenance switch", () => {
  it("pauses every model call until it is turned off, and needs the CSRF token", async () => {
    const admin = await webSignIn(ADMIN);
    const student = await appSignIn("paused@example.com");
    const noCsrf = await SELF.fetch(`${base}/v1/admin/maintenance`, {
      method: "POST",
      headers: { cookie: admin.cookie, "content-type": "application/json" },
      body: JSON.stringify({ paused: true }),
    });
    expect(noCsrf.status).toBe(403);
    expect((await asAdmin(admin, "/v1/admin/maintenance", { method: "POST", body: JSON.stringify({ paused: "yes" }) })).status).toBe(400);

    const on = await asAdmin(admin, "/v1/admin/maintenance", { method: "POST", body: JSON.stringify({ paused: true }) });
    expect((await on.json<{ maintenance: { paused: boolean } }>()).maintenance.paused).toBe(true);
    const blocked = await chat(student.accessToken);
    expect(blocked.status).toBe(503);
    expect(await blocked.json()).toMatchObject({ error: { code: "spend_kill" } });

    const status = await asAdmin(admin, "/v1/admin/status");
    expect(await status.json()).toMatchObject({ maintenance: { paused: true }, envKillSwitch: false });

    await asAdmin(admin, "/v1/admin/maintenance", { method: "POST", body: JSON.stringify({ paused: false }) });
    expect((await chat(student.accessToken)).status).toBe(200);
  });
});

describe("revenue and margin maths", () => {
  const money: MoneyAssumptions = { vatRate: 0.23, feePercent: 5, feeFixedCents: 50, usdToEur: 0.86 };
  const plans = loadConfig({ ENVIRONMENT: "test" } as Env).plans;

  it("takes VAT and Paddle's fee out of the tax-inclusive EUR price", () => {
    // €23.00 gross: 2300 / 1.23 = 1869.9, fee 115 + 50 → 1705.
    expect(monthlyRevenue(plans.plus, "month", money)).toEqual({ grossCents: 2300, netCents: 1705 });
    // €230/year: 23000 / 1.23 = 18699.2, fee 1150 + 50 → 17499.2 / 12 = 1458.
    expect(monthlyRevenue(plans.plus, "year", money)).toEqual({ grossCents: 1917, netCents: 1458 });
  });

  it("puts a plan's cost per member next to what one member pays", () => {
    const now = new Date("2026-11-15T12:00:00Z");
    const sub = (userId: string, plan: "plus" | "pro") => ({
      userId, plan, status: "active", interval: "month" as const, paddleCustomerId: null, paddleSubscriptionId: null,
      currentPeriodEnd: new Date("2026-12-01T00:00:00Z"), updatedAt: now,
    });
    const row = (userId: string, costUsdMicros: number, day = "2026-11-15") => ({ day, userId, kind: "chat", model: "m", requests: 1, costUsdMicros });
    const usage = [row("p1", 3_000_000), row("p2", 1_000_000), row("f1", 100_000), row("f1", 50_000, "2026-11-14")];
    const dashboard = buildDashboard({
      now, days: 30, totalUsers: 3, signups: [{ day: "2026-11-14", count: 3 }],
      usage, monthUsage: usage, subscriptions: [sub("p1", "plus"), sub("p2", "plus")], plans, money,
    });
    const plus = dashboard.costs.byPlan.find((p) => p.plan === "plus");
    // $2.00 per member over 30 days → €1.72; €17.05 net → €15.33 margin, 89.9%.
    expect(plus).toMatchObject({ members: 2, cost30dPerUserEurCents: 172, netPerUserCents: 1705, marginPerUserCents: 1533, marginPercent: 89.9 });
    const free = dashboard.costs.byPlan.find((p) => p.plan === "free");
    expect(free).toMatchObject({ members: 1, cost30dPerUserUsdMicros: 150_000, marginPercent: null });
    expect(dashboard.revenue).toMatchObject({ mrrGrossCents: 4600, mrrNetCents: 3410 });
    expect(dashboard.activity).toMatchObject({ dau: 3, wau: 3 });
    expect(dashboard.users.signups).toHaveLength(30);
  });
});
