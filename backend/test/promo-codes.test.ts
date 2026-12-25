import { fetchMock, SELF } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { MemoryRepo } from "../src/db/memory";
import { countSignup, normalizeCode } from "../src/growth";
import { applyPaddleNotification, createPaddleDiscount, setPaddleDiscountActive } from "../src/paddle";
import type { Env } from "../src/types";

const secret = "test-secret-test-secret-test-secret";
const testHeaders = { "x-test-token": secret, "content-type": "application/json" };
const base = "https://learnlayer.test";
const ADMIN = "boss@example.com";

beforeAll(() => {
  fetchMock.activate();
  fetchMock.disableNetConnect();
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

async function webSignIn(email: string, promo?: string): Promise<{ cookie: string; csrf: string }> {
  const verified = await SELF.fetch(`${base}/v1/auth/web/email/verify`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code: await code(email), promo }),
  });
  const cookie = (verified.headers.getSetCookie?.() ?? []).map((c) => c.split(";")[0]).join("; ");
  const csrf = decodeURIComponent(cookie.split("; ").find((p) => p.startsWith("ll_csrf="))?.slice(8) ?? "");
  return { cookie, csrf };
}

async function appSignIn(email: string): Promise<{ accessToken: string }> {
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

function checkout(token: string, body: Record<string, unknown>): Promise<Response> {
  return SELF.fetch(`${base}/v1/billing/checkout`, {
    method: "POST",
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify({ plan: "pro", interval: "month", ...body }),
  });
}

describe("influencer codes", () => {
  it("lets the admin create and switch off a code, and checkout accepts only live codes", async () => {
    const admin = await webSignIn(ADMIN);
    expect((await asAdmin(admin, "/v1/admin/codes", { code: "a", label: "Ana", percent: 20 })).status).toBe(400);
    expect((await asAdmin(admin, "/v1/admin/codes", { code: "ANA20", label: "Ana", percent: 0 })).status).toBe(400);
    expect((await asAdmin(admin, "/v1/admin/codes", { code: "ANA20", label: "", percent: 20 })).status).toBe(400);
    expect((await asAdmin(admin, "/v1/admin/codes", { code: "ANA20", label: "Ana", percent: 20, months: 30 })).status).toBe(400);
    const made = await asAdmin(admin, "/v1/admin/codes", { code: " ana20 ", label: "Ana (TikTok)", percent: 20, months: 3 });
    expect(made.status).toBe(200);
    expect((await made.json<{ code: unknown }>()).code).toMatchObject({ code: "ANA20", percent: 20, months: 3, active: true, inPaddle: false });
    expect((await asAdmin(admin, "/v1/admin/codes", { code: "Ana20", label: "Again", percent: 10 })).status).toBe(409);

    const looked = await SELF.fetch(`${base}/v1/promo/ana20`);
    expect(await looked.json()).toEqual({ code: "ANA20", percent: 20, months: 3 });
    expect((await SELF.fetch(`${base}/v1/promo/NOPE99`)).status).toBe(404);

    const student = await appSignIn("buyer@example.com");
    expect((await checkout(student.accessToken, { code: "NOPE99" })).status).toBe(400);
    expect((await checkout(student.accessToken, { code: "ana20" })).status).toBe(200);
    expect((await checkout(student.accessToken, { code: "" })).status).toBe(200);

    expect((await asAdmin(admin, "/v1/admin/codes/ANA20/active", { active: false })).status).toBe(200);
    expect((await SELF.fetch(`${base}/v1/promo/ANA20`)).status).toBe(404);
    expect((await checkout(student.accessToken, { code: "ANA20" })).status).toBe(400);

    const growth = await (await asAdmin(admin, "/v1/admin/growth")).json<{ codes: Array<{ code: string; active: boolean; customers: number }> }>();
    expect(growth.codes).toMatchObject([{ code: "ANA20", active: false, customers: 0 }]);
    const actions = await (await asAdmin(admin, "/v1/admin/actions")).json<{ actions: Array<{ action: string }> }>();
    expect(actions.actions.map((a) => a.action)).toEqual(expect.arrayContaining(["code.create", "code.disable"]));

    // Only the site's admin session can make codes.
    expect((await SELF.fetch(`${base}/v1/admin/codes`, { method: "POST", headers: { authorization: `Bearer ${student.accessToken}` }, body: "{}" })).status).toBe(404);
  });

  it("counts new accounts per code, once per account, and only for live codes", async () => {
    const admin = await webSignIn(ADMIN);
    for (const name of ["ANA20", "RUI20"]) await asAdmin(admin, "/v1/admin/codes", { code: name, label: name, percent: 20, months: 3 });
    await asAdmin(admin, "/v1/admin/codes/RUI20/active", { active: false });

    await webSignIn("new1@example.com", "ana20");
    await webSignIn("new2@example.com", "ANA20");
    await webSignIn("new1@example.com", "ANA20"); // signs in again: not a new account
    await webSignIn("new3@example.com"); // no code
    // A code that is off, unknown or malformed never gets in the way of the sign-in.
    for (const [i, bad] of ["RUI20", "NOPE99", "<script>"].entries()) {
      expect((await webSignIn(`other${i}@example.com`, bad)).cookie).toContain("ll_session=");
    }

    const growth = await (await asAdmin(admin, "/v1/admin/growth")).json<{ codes: Array<{ code: string; signups: number }> }>();
    expect(Object.fromEntries(growth.codes.map((c) => [c.code, c.signups]))).toEqual({ ANA20: 2, RUI20: 0 });
  });

  it("signs people in even when the count can't be written", async () => {
    const repo = new MemoryRepo();
    repo.countPromoSignup = () => Promise.reject(new Error("relation does not exist"));
    await expect(countSignup(repo, "ANA20", new Date())).resolves.toBeUndefined();
  });

  it("normalizes codes", () => {
    expect(normalizeCode(" ana20 ")).toBe("ANA20");
    expect(normalizeCode("ab")).toBeNull();
    expect(normalizeCode("ANA-20")).toBeNull();
    expect(normalizeCode(20)).toBeNull();
  });
});

describe("Paddle discounts", () => {
  const env = { PADDLE_API_KEY: "pdl_sdbx_test", PADDLE_API_BASE: "https://sandbox-api.paddle.com" } as unknown as Env;

  it("creates a recurring percentage discount and archives it", async () => {
    let sent: Record<string, unknown> = {};
    fetchMock
      .get("https://sandbox-api.paddle.com")
      .intercept({ path: "/discounts", method: "POST" })
      .reply(({ body }) => {
        sent = JSON.parse(String(body));
        return { statusCode: 201, data: JSON.stringify({ data: { id: "dsc_01test" } }), responseOptions: { headers: { "content-type": "application/json" } } };
      });
    expect(await createPaddleDiscount(env, { code: "ANA20", label: "Ana", percent: 20, months: 3 })).toEqual({ ok: true, discountId: "dsc_01test" });
    expect(sent).toMatchObject({ type: "percentage", amount: "20", code: "ANA20", enabled_for_checkout: true, recur: true, maximum_recurring_intervals: 3 });

    fetchMock.get("https://sandbox-api.paddle.com").intercept({ path: "/discounts/dsc_01test", method: "PATCH" }).reply(200, "{}");
    expect(await setPaddleDiscountActive(env, "dsc_01test", false)).toBe(true);
  });

  it("refuses live Paddle and reports a refused discount", async () => {
    const live = { ...env, PADDLE_API_BASE: "https://api.paddle.com" } as Env;
    expect(await createPaddleDiscount(live, { code: "X123", label: "x", percent: 5, months: null })).toEqual({ ok: false, reason: "live_refused" });
    fetchMock.get("https://sandbox-api.paddle.com").intercept({ path: "/discounts", method: "POST" }).reply(409, "{}");
    expect(await createPaddleDiscount(env, { code: "X123", label: "x", percent: 5, months: null })).toEqual({ ok: false, reason: "failed" });
  });

  it("records each paid transaction that used a code, once, and keeps it after the account is erased", async () => {
    const repo = new MemoryRepo();
    const now = new Date("2026-11-15T10:00:00Z");
    await repo.insertUser({ id: "u1", email: "u1@example.com", displayName: null, createdAt: now });
    await repo.createPromoCode({ code: "ANA20", label: "Ana", percent: 20, months: null, paddleDiscountId: "dsc_1", active: true, createdAt: now });
    const paid = (id: string, discount: string | null) => ({
      event_id: `evt_${id}`,
      event_type: "transaction.completed",
      occurred_at: now.toISOString(),
      data: { id, discount_id: discount, currency_code: "EUR", details: { totals: { grand_total: "799" } }, custom_data: { user_id: "u1" } },
    });
    await applyPaddleNotification(repo, paid("txn_1", "dsc_1"), now);
    await applyPaddleNotification(repo, paid("txn_1", "dsc_1"), now);
    await applyPaddleNotification(repo, paid("txn_2", "dsc_1"), now);
    await applyPaddleNotification(repo, paid("txn_3", null), now);
    await applyPaddleNotification(repo, paid("txn_4", "dsc_other"), now);
    expect(await repo.adminPromoStats()).toMatchObject([{ code: "ANA20", customers: 1, payments: 2, revenue: [{ currency: "EUR", cents: 1598 }] }]);

    await repo.deleteAccount("u1");
    expect(await repo.adminPromoStats()).toMatchObject([{ payments: 2, revenue: [{ currency: "EUR", cents: 1598 }] }]);
  });
});
