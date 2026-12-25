// Plus to Pro: one subscription, changed in place, never charged more than the student saw.
import { createExecutionContext, env, fetchMock, SELF } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { createApp } from "../src/app";
import { signPaddle } from "../src/crypto";
import type { Env } from "../src/types";

const site = "https://learnlayer.test";
const testHeaders = { "x-test-token": "test-secret-test-secret-test-secret", "content-type": "application/json" };
const app = createApp();
/** The Worker with a Paddle key, as in production. The other tests run without one, so they never reach Paddle. */
const paidEnv = {
  ...(env as unknown as Env),
  PADDLE_API_KEY: "test-paddle-key",
  PADDLE_PRICE_YEARLY: "pri_plus_year",
  PADDLE_PRICE_PRO_YEARLY: "pri_pro_year",
  PADDLE_PRICE_USD_MONTHLY: "pri_plus_usd",
  PADDLE_PRICE_USD_PRO_MONTHLY: "pri_pro_usd",
} as Env;

type Sent = { method: string; path: string; body: Record<string, unknown> | null };
let sent: Sent[] = [];
let live: Record<string, unknown>;
let preview: { status: number; body: unknown };
let change: (() => { status: number; body: unknown }) | null = null;

const subscription = (priceId: string, extra: Record<string, unknown> = {}) => ({
  id: "sub_up",
  status: "active",
  customer_id: "ctm_up",
  currency_code: "EUR",
  items: [{ price: { id: priceId }, quantity: 1 }],
  billing_cycle: { interval: "month" },
  current_billing_period: { ends_at: "2027-01-12T00:00:00Z" },
  next_billed_at: "2027-01-12T00:00:00Z",
  updated_at: "2026-12-25T10:00:00Z",
  scheduled_change: null,
  ...extra,
});

const quote = (due: string, extra: Record<string, unknown> = {}) => ({
  data: {
    ...subscription("pri_pro_test"),
    immediate_transaction: { details: { totals: { grand_total: due, currency_code: "EUR" } } },
    recurring_transaction_details: { totals: { grand_total: "5000", currency_code: "EUR" } },
    update_summary: { result: { action: "charge", amount: due, currency_code: "EUR" } },
    ...extra,
  },
});

const changes = () => sent.filter((call) => call.method === "PATCH" && !call.path.endsWith("/preview"));

beforeAll(() => {
  fetchMock.activate();
  fetchMock.disableNetConnect();
  const paddle = fetchMock.get("https://sandbox-api.paddle.com");
  const note = (method: string) => (options: { path: string; body?: unknown }) => {
    sent.push({ method, path: options.path, body: options.body ? (JSON.parse(String(options.body)) as Record<string, unknown>) : null });
  };
  const json = { headers: { "content-type": "application/json" } };
  paddle
    .intercept({ path: () => true, method: "GET" })
    .reply((options) => {
      note("GET")(options);
      return { statusCode: 200, data: JSON.stringify({ data: live }), responseOptions: json };
    })
    .persist();
  paddle
    .intercept({ path: () => true, method: "PATCH" })
    .reply((options) => {
      note("PATCH")(options);
      const answer = options.path.endsWith("/preview") ? preview : change!();
      return { statusCode: answer.status, data: JSON.stringify(answer.body), responseOptions: json };
    })
    .persist();
  // Anything that would start a second purchase has no interceptor, so it fails the test.
});

afterAll(() => fetchMock.deactivate());

beforeEach(async () => {
  await SELF.fetch(`${site}/v1/test/reset`, { method: "POST", headers: testHeaders });
  sent = [];
  live = subscription("pri_plus_test");
  preview = { status: 200, body: quote("1893") };
  change = () => {
    live = subscription("pri_pro_test", { updated_at: "2026-12-25T10:05:00Z" });
    return { status: 200, body: { data: live } };
  };
});

async function account(email: string, priceId: string | null, patch: Record<string, unknown> = {}): Promise<string> {
  await SELF.fetch(`${site}/v1/auth/email/start`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ email }) });
  const mailbox = await SELF.fetch(`${site}/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
  const { code } = await mailbox.json<{ code: string }>();
  const verified = await SELF.fetch(`${site}/v1/auth/email/verify`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code, deviceName: "Test Mac" }),
  });
  const { accessToken, user } = await verified.json<{ accessToken: string; user: { id: string } }>();
  if (priceId) {
    const raw = JSON.stringify({
      event_id: `evt_${email}`,
      event_type: "subscription.activated",
      occurred_at: "2026-12-12T00:00:00Z",
      data: { ...subscription(priceId), custom_data: { user_id: user.id }, ...patch },
    });
    const signature = await signPaddle(raw, "test-webhook-secret", Math.floor(Date.now() / 1000));
    const hook = await SELF.fetch(`${site}/v1/paddle/webhook`, { method: "POST", headers: { "content-type": "application/json", "paddle-signature": signature }, body: raw });
    expect(await hook.json()).toMatchObject({ applied: true });
  }
  return accessToken;
}

const post = (path: string, token: string, body: unknown = {}, bindings: Env = paidEnv) =>
  app.request(
    `${site}${path}`,
    { method: "POST", headers: { authorization: `Bearer ${token}`, "content-type": "application/json" }, body: JSON.stringify(body) },
    bindings,
    createExecutionContext(),
  );

const planOf = async (token: string) => {
  const me = await SELF.fetch(`${site}/v1/me`, { headers: { authorization: `Bearer ${token}` } });
  return (await me.json<{ plan: { id: string } }>()).plan.id;
};

const code = async (response: Response) => (await response.json<{ error: { code: string } }>()).error.code;

describe("Plus to Pro", () => {
  it("shows Paddle's amount without changing anything", async () => {
    const token = await account("quote@example.com", "pri_plus_test");
    const response = await post("/v1/billing/upgrade/preview", token);
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({
      dueNowCents: 1893,
      currency: "EUR",
      interval: "month",
      renewalCents: 5000,
      renewsAt: "2027-01-12T00:00:00Z",
      endsAt: null,
    });
    expect(changes()).toEqual([]);
    expect(await planOf(token)).toBe("plus");
  });

  it("swaps the price on the same subscription, and Pro is on right away", async () => {
    const token = await account("up@example.com", "pri_plus_test");
    const response = await post("/v1/billing/upgrade", token, { maxDueCents: 1893 });
    expect(await response.json()).toEqual({ ok: true, active: true });
    expect(changes()).toEqual([
      {
        method: "PATCH",
        path: "/subscriptions/sub_up",
        body: { items: [{ price_id: "pri_pro_test", quantity: 1 }], proration_billing_mode: "prorated_immediately", on_payment_failure: "prevent_change" },
      },
    ]);
    expect(await planOf(token)).toBe("pro");
    // A second click finds Pro and sends nothing.
    const again = await post("/v1/billing/upgrade", token, { maxDueCents: 1893 });
    expect(again.status).toBe(409);
    expect(await code(again)).toBe("already_pro");
    expect(changes()).toHaveLength(1);
  });

  it("keeps the interval and the currency the student already pays in", async () => {
    const yearly = await account("year@example.com", "pri_plus_test");
    live = subscription("pri_plus_year");
    await post("/v1/billing/upgrade", yearly, { maxDueCents: 1893 });
    expect(changes()[0]?.body?.items).toEqual([{ price_id: "pri_pro_year", quantity: 1 }]);
    sent = [];
    const dollars = await account("usd@example.com", "pri_plus_test");
    live = subscription("pri_plus_usd");
    await post("/v1/billing/upgrade", dollars, { maxDueCents: 1893 });
    expect(changes()[0]?.body?.items).toEqual([{ price_id: "pri_pro_usd", quantity: 1 }]);
  });

  it("does not charge when Paddle already bills Pro and our copy is behind", async () => {
    const token = await account("behind@example.com", "pri_plus_test");
    live = subscription("pri_pro_test");
    const response = await post("/v1/billing/upgrade", token, { maxDueCents: 1893 });
    expect(await code(response)).toBe("already_pro");
    expect(changes()).toEqual([]);
    expect(await planOf(token)).toBe("pro");
  });

  it("refuses to charge more than the student agreed to", async () => {
    const token = await account("more@example.com", "pri_plus_test");
    preview = { status: 200, body: quote("2700") };
    expect(await code(await post("/v1/billing/upgrade", token, { maxDueCents: 1893 }))).toBe("amount_changed");
    expect((await post("/v1/billing/upgrade", token, {})).status).toBe(400);
    expect(changes()).toEqual([]);
  });

  it("stays on Plus when the payment is declined", async () => {
    const token = await account("declined@example.com", "pri_plus_test");
    change = () => ({ status: 400, body: { error: { type: "request_error", code: "subscription_payment_declined" } } });
    const response = await post("/v1/billing/upgrade", token, { maxDueCents: 1893 });
    expect(response.status).toBe(402);
    expect(await code(response)).toBe("payment_declined");
    expect(await planOf(token)).toBe("plus");
  });

  it("says it can't tell when Paddle fails halfway", async () => {
    const token = await account("halfway@example.com", "pri_plus_test");
    change = () => ({ status: 503, body: {} });
    expect(await code(await post("/v1/billing/upgrade", token, { maxDueCents: 1893 }))).toBe("upgrade_unconfirmed");
  });

  it("shows no amount when Paddle gives none", async () => {
    const token = await account("noamount@example.com", "pri_plus_test");
    preview = { status: 200, body: { data: subscription("pri_pro_test") } };
    expect(await code(await post("/v1/billing/upgrade/preview", token))).toBe("upgrade_failed");
  });

  it("keeps a cancellation the student asked for, and says when Pro ends", async () => {
    const token = await account("ending@example.com", "pri_plus_test");
    const ending = { scheduled_change: { action: "cancel", effective_at: "2027-01-12T00:00:00Z" }, next_billed_at: null };
    preview = { status: 200, body: quote("1893", ending) };
    const response = await post("/v1/billing/upgrade/preview", token);
    expect(await response.json()).toMatchObject({ dueNowCents: 1893, renewalCents: null, renewsAt: null, endsAt: "2027-01-12T00:00:00Z" });
    await post("/v1/billing/upgrade", token, { maxDueCents: 1893 });
    expect(changes()[0]?.body).not.toHaveProperty("scheduled_change");
  });

  it("is only for an active Plus subscription", async () => {
    const free = await account("free@example.com", null);
    expect(await code(await post("/v1/billing/upgrade/preview", free))).toBe("not_upgradable");
    const late = await account("late@example.com", "pri_plus_test", { status: "past_due", id: "sub_late", customer_id: "ctm_late" });
    expect(await code(await post("/v1/billing/upgrade/preview", late))).toBe("not_upgradable");
    expect(sent).toEqual([]);
    // Our copy says active but Paddle says otherwise: Paddle decides.
    const paused = await account("paused@example.com", "pri_plus_test", { id: "sub_p", customer_id: "ctm_p" });
    live = subscription("pri_plus_test", { status: "past_due" });
    expect(await code(await post("/v1/billing/upgrade", paused, { maxDueCents: 1893 }))).toBe("not_upgradable");
    expect(changes()).toEqual([]);
  });

  it("answers 503 without a Paddle key and 401 without a session", async () => {
    const token = await account("nokey@example.com", "pri_plus_test");
    expect((await post("/v1/billing/upgrade", token, { maxDueCents: 1893 }, env as unknown as Env)).status).toBe(503);
    expect((await SELF.fetch(`${site}/v1/billing/upgrade`, { method: "POST" })).status).toBe(401);
    expect(sent).toEqual([]);
  });
});
