import { env, fetchMock, SELF } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { signPaddle } from "../src/crypto";
import { usageFromSSE } from "../src/pricing";

const secret = "test-secret-test-secret-test-secret";
const testHeaders = { "x-test-token": secret, "content-type": "application/json" };
const sse = [
  'data: {"choices":[{"delta":{"content":"Hi"}}]}',
  "",
  'data: {"choices":[{"finish_reason":"stop"}],"usage":{"prompt_tokens":3,"completion_tokens":1,"cost":0.002}}',
  "",
  "data: [DONE]",
  "",
].join("\n");
let lastUpstream = "";
let upstreamCalls = 0;

// A stream with no usage chunk: what a client that hangs up early leaves behind. Its id names the generation whose
// real cost OpenRouter reports afterwards.
const unsettledStream = (id: string) =>
  [
    `data: {"id":"${id}","choices":[{"delta":{"content":"Hi"}}]}`,
    "",
    ...Array.from({ length: 50 }, () => `data: {"id":"${id}","choices":[{"delta":{"content":"more"}}]}\n`),
  ].join("\n");

beforeAll(() => {
  fetchMock.activate();
  fetchMock.disableNetConnect();
  const openrouter = fetchMock.get("https://openrouter.ai");
  // Registered first, so these win over the general chat reply below.
  openrouter
    .intercept({ path: "/api/v1/chat/completions", method: "POST", body: (body) => String(body).includes("cancel-known-cost") })
    .reply(200, () => unsettledStream("gen-known-cost"), { headers: { "content-type": "text/event-stream" } })
    .persist();
  openrouter
    .intercept({ path: "/api/v1/chat/completions", method: "POST", body: (body) => String(body).includes("cancel-unknown-cost") })
    .reply(200, () => unsettledStream("gen-unknown-cost"), { headers: { "content-type": "text/event-stream" } })
    .persist();
  openrouter
    .intercept({ path: (path) => path.startsWith("/api/v1/generation?id=gen-known-cost"), method: "GET" })
    .reply(200, JSON.stringify({ data: { id: "gen-known-cost", total_cost: 0.25 } }), { headers: { "content-type": "application/json" } })
    .persist();
  openrouter
    .intercept({ path: (path) => path.startsWith("/api/v1/generation?id=gen-unknown-cost"), method: "GET" })
    .reply(404, JSON.stringify({ error: { message: "not found" } }))
    .persist();
  fetchMock
    .get("https://openrouter.ai")
    .intercept({ path: "/api/v1/chat/completions", method: "POST" })
    .reply(
      200,
      (options) => {
        upstreamCalls++;
        lastUpstream = String(options.body ?? "");
        const parsed = JSON.parse(lastUpstream || "{}") as { stream?: boolean };
        if (parsed.stream) return sse;
        return JSON.stringify({
          choices: [{ message: { content: "ok" }, finish_reason: "stop" }],
          usage: { prompt_tokens: 12, completion_tokens: 4, cost: 0.001 },
        });
      },
      { headers: { "content-type": "application/json" } },
    )
    .persist();
});

afterAll(() => {
  fetchMock.deactivate();
});

beforeEach(async () => {
  const response = await SELF.fetch("https://learnlayer.test/v1/test/reset", { method: "POST", headers: testHeaders });
  expect(response.status).toBe(200);
});

describe("health and plans", () => {
  it("answers the health check without a database", async () => {
    const response = await SELF.fetch("https://learnlayer.test/health");
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ ok: true, service: "learnlayer-api" });
  });

  it("publishes prices from config", async () => {
    const response = await SELF.fetch("https://learnlayer.test/v1/plans");
    const body = await response.json<{
      currency: string;
      taxIncluded: boolean;
      plans: Array<{
        id: string;
        monthlyPriceCents: number;
        yearlyPriceCents: number | null;
        monthlyCreditLimit: number;
        dailyCreditLimit: number;
        weeklyCreditLimit: number | null;
      }>;
    }>();
    expect(body.currency).toBe("USD"); // no cf-ipcountry in tests → USD
    expect(body.taxIncluded).toBe(false);
    expect((body as { taxMode?: string }).taxMode).toBe("external");
    expect(body.plans.map((plan) => plan.id)).toEqual(["free", "plus", "pro"]);
    const plus = body.plans.find((plan) => plan.id === "plus");
    // USD prices come from wrangler.toml: 19,99 $ and 44,99 $, tax added at checkout.
    expect(plus?.monthlyPriceCents).toBe(1999);
    expect(plus?.yearlyPriceCents).toBeNull(); // closed in vitest bindings
    const pro = body.plans.find((plan) => plan.id === "pro");
    expect(pro?.monthlyPriceCents).toBe(4499);
    expect(pro?.yearlyPriceCents).toBe(44900);
    expect(pro?.monthlyCreditLimit).toBe(1600);
    expect(pro?.dailyCreditLimit).toBe(160);
    expect(pro?.weeklyCreditLimit).toBe(400);
  });

  it("picks EUR with VAT included for a eurozone country", async () => {
    const response = await SELF.fetch("https://learnlayer.test/v1/plans", { headers: { "cf-ipcountry": "PT" } });
    const body = await response.json<{ currency: string; taxIncluded: boolean; taxMode: string }>();
    expect(body.currency).toBe("EUR");
    expect(body.taxIncluded).toBe(true);
    expect(body.taxMode).toBe("internal");
  });

  it("picks pounds with VAT included for the UK", async () => {
    const response = await SELF.fetch("https://learnlayer.test/v1/plans", { headers: { "cf-ipcountry": "GB" } });
    const body = await response.json<{ currency: string; taxIncluded: boolean; plans: Array<{ id: string; monthlyPriceCents: number }> }>();
    expect(body.currency).toBe("GBP");
    expect(body.taxIncluded).toBe(true);
    expect(body.plans.find((plan) => plan.id === "plus")?.monthlyPriceCents).toBe(1999);
  });

  it("publishes USD prices as tax-exclusive when currency=USD", async () => {
    const response = await SELF.fetch("https://learnlayer.test/v1/plans?currency=USD");
    const body = await response.json<{ currency: string; taxIncluded: boolean; taxMode: string }>();
    expect(body.currency).toBe("USD");
    expect(body.taxIncluded).toBe(false);
    expect(body.taxMode).toBe("external");
  });
});

describe("security headers (ronda 2, M5)", () => {
  it("sends nosniff, no framing, a referrer policy, HSTS and a closed CSP on API answers", async () => {
    for (const path of ["/health", "/v1/plans", "/v1/me", "/v1/nowhere"]) {
      const response = await SELF.fetch(`https://learnlayer.test${path}`);
      expect(response.headers.get("x-content-type-options"), path).toBe("nosniff");
      expect(response.headers.get("x-frame-options"), path).toBe("DENY");
      expect(response.headers.get("referrer-policy"), path).toBe("strict-origin-when-cross-origin");
      expect(response.headers.get("strict-transport-security"), path).toBe("max-age=31536000; includeSubDomains");
      expect(response.headers.get("content-security-policy"), path).toBe("default-src 'none'; frame-ancestors 'none'");
    }
  });

  it("keeps HSTS off plain-HTTP local runs", async () => {
    const response = await SELF.fetch("http://learnlayer.test/health");
    expect(response.headers.get("strict-transport-security")).toBeNull();
  });
});

describe("passwordless auth", () => {
  it("signs in with an emailed code, refreshes, and logs out", async () => {
    const email = "ada@example.com";
    const started = await SELF.fetch("https://learnlayer.test/v1/auth/email/start", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email }),
    });
    expect(started.status).toBe(200);
    const startBody = await started.json<{ devCode?: string }>();
    expect(startBody.devCode).toBeUndefined();

    const mailbox = await SELF.fetch(`https://learnlayer.test/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
    const { code } = await mailbox.json<{ code: string }>();
    expect(code).toMatch(/^\d{6}$/);

    const wrong = await SELF.fetch("https://learnlayer.test/v1/auth/email/verify", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email, code: "000000", deviceName: "Test Mac" }),
    });
    expect(wrong.status).toBe(400);

    const verified = await SELF.fetch("https://learnlayer.test/v1/auth/email/verify", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email, code, deviceName: "Test Mac" }),
    });
    expect(verified.status).toBe(200);
    const tokens = await verified.json<{ accessToken: string; refreshToken: string; user: { email: string } }>();
    expect(tokens.user.email).toBe(email);

    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    const account = await me.json<{ plan: { id: string }; usage: { monthlyLimit: number; monthly: { limitUsdMicros: number } } }>();
    expect(account.plan.id).toBe("free");
    expect(account.usage.monthly.limitUsdMicros).toBe(4800);
    expect(account.usage.monthlyLimit).toBe(1); // legacy: credits from micros

    const refreshed = await SELF.fetch("https://learnlayer.test/v1/auth/refresh", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ refreshToken: tokens.refreshToken }),
    });
    expect(refreshed.status).toBe(200);
    const next = await refreshed.json<{ accessToken: string; refreshToken: string }>();
    expect(next.refreshToken).not.toBe(tokens.refreshToken);

    const reused = await SELF.fetch("https://learnlayer.test/v1/auth/refresh", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ refreshToken: tokens.refreshToken }),
    });
    expect(reused.status).toBe(401);

    const loggedOut = await SELF.fetch("https://learnlayer.test/v1/auth/logout", {
      method: "POST",
      headers: { authorization: `Bearer ${next.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ refreshToken: next.refreshToken }),
    });
    expect(loggedOut.status).toBe(200);
  });

  it("leaves Sign in with Apple unimplemented", async () => {
    const response = await SELF.fetch("https://learnlayer.test/v1/auth/apple", { method: "POST", body: "{}" });
    expect(response.status).toBe(501);
    const google = await SELF.fetch("https://learnlayer.test/v1/auth/google/start");
    expect(google.status).toBe(501);
    const providers = await SELF.fetch("https://learnlayer.test/v1/auth/providers");
    expect(await providers.json()).toMatchObject({ apple: false, google: false, email: true });
  });
});

describe("codes and refresh tokens under pressure (ronda 2, M2 and B1)", () => {
  const post = (path: string, body: unknown) =>
    SELF.fetch(`https://learnlayer.test${path}`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });

  it("kills a code after five wrong guesses sent at once, and the right code then fails too", async () => {
    const email = "guesses@example.com";
    await post("/v1/auth/email/start", { email });
    const mailbox = await SELF.fetch(`https://learnlayer.test/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
    const { code } = await mailbox.json<{ code: string }>();
    const wrong = Array.from({ length: 20 }, (_, i) => String((Number(code) + 1 + i) % 1_000_000).padStart(6, "0"));
    const answers = await Promise.all(wrong.map((guess) => post("/v1/auth/email/verify", { email, code: guess, deviceName: "x" })));
    expect(answers.every((answer) => answer.status === 400)).toBe(true);
    expect((await post("/v1/auth/email/verify", { email, code, deviceName: "x" })).status).toBe(400);
  });

  it("opens one session for one code, even when it is sent twice at once", async () => {
    const email = "twice-code@example.com";
    await post("/v1/auth/email/start", { email });
    const mailbox = await SELF.fetch(`https://learnlayer.test/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
    const { code } = await mailbox.json<{ code: string }>();
    const [a, b] = await Promise.all([1, 2].map(() => post("/v1/auth/email/verify", { email, code, deviceName: "x" })));
    expect([a.status, b.status].sort()).toEqual([200, 400]);
  });

  it("refreshes a token once; a quick retry of the old one is refused without signing the device out", async () => {
    const tokens = await signIn("rotate@example.com");
    const first = await post("/v1/auth/refresh", { refreshToken: tokens.refreshToken });
    expect(first.status).toBe(200);
    const fresh = await first.json<{ accessToken: string; refreshToken: string }>();
    expect((await post("/v1/auth/refresh", { refreshToken: tokens.refreshToken })).status).toBe(401);
    // Inside the grace period: the new pair still works.
    expect((await post("/v1/auth/refresh", { refreshToken: fresh.refreshToken })).status).toBe(200);
  });
});

describe("plans, paddle, and the model proxy", () => {
  it("refuses a yearly checkout until a price exists and stubs monthly without a Paddle key", async () => {
    const tokens = await signIn("monthly@example.com");
    const year = await SELF.fetch("https://learnlayer.test/v1/billing/checkout", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ interval: "year" }),
    });
    expect(year.status).toBe(409);
    const month = await SELF.fetch("https://learnlayer.test/v1/billing/checkout", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ interval: "month" }),
    });
    expect(month.status).toBe(200);
    expect(await month.json()).toMatchObject({ url: null, stub: true });
    const pro = await SELF.fetch("https://learnlayer.test/v1/billing/checkout", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ interval: "year", plan: "pro" }),
    });
    expect(pro.status).toBe(200);
    expect(await pro.json()).toMatchObject({ url: null, stub: true });
    const unknown = await SELF.fetch("https://learnlayer.test/v1/billing/checkout", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ interval: "month", plan: "gold" }),
    });
    expect(unknown.status).toBe(400);
  });

  it("verifies a Paddle webhook and upgrades the plan", async () => {
    const tokens = await signIn("paid@example.com");
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    const userId = (await me.json<{ user: { id: string } }>()).user.id;
    const raw = JSON.stringify({
      event_id: "evt_test_1",
      event_type: "subscription.activated",
      data: {
        id: "sub_test_1",
        status: "active",
        customer_id: "ctm_test_1",
        custom_data: { user_id: userId },
        items: [{ price: { id: "pri_plus_test" } }],
        billing_cycle: { interval: "month" },
        current_billing_period: { ends_at: "2026-11-26T00:00:00Z" },
      },
    });
    const signature = await signPaddle(raw, "test-webhook-secret", Math.floor(Date.now() / 1000));
    const response = await SELF.fetch("https://learnlayer.test/v1/paddle/webhook", {
      method: "POST",
      headers: { "content-type": "application/json", "paddle-signature": signature },
      body: raw,
    });
    expect(response.status).toBe(200);
    const again = await SELF.fetch("https://learnlayer.test/v1/paddle/webhook", {
      method: "POST",
      headers: { "content-type": "application/json", "paddle-signature": signature },
      body: raw,
    });
    expect(await again.json()).toMatchObject({ duplicate: true });
    const upgraded = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    expect((await upgraded.json<{ plan: { id: string } }>()).plan.id).toBe("plus");

    const forged = await SELF.fetch("https://learnlayer.test/v1/paddle/webhook", {
      method: "POST",
      headers: { "content-type": "application/json", "paddle-signature": "ts=1;h1=deadbeef" },
      body: raw,
    });
    expect(forged.status).toBe(401);
  });

  it("gives the Pro allowance when the webhook carries a Pro price", async () => {
    const tokens = await signIn("pro@example.com");
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    const userId = (await me.json<{ user: { id: string } }>()).user.id;
    const raw = JSON.stringify({
      event_id: "evt_test_pro",
      event_type: "subscription.activated",
      data: {
        id: "sub_test_pro",
        status: "active",
        customer_id: "ctm_test_pro",
        custom_data: { user_id: userId },
        billing_cycle: { interval: "month" },
        items: [{ price: { id: "pri_pro_test" } }],
      },
    });
    const signature = await signPaddle(raw, "test-webhook-secret", Math.floor(Date.now() / 1000));
    const response = await SELF.fetch("https://learnlayer.test/v1/paddle/webhook", {
      method: "POST",
      headers: { "content-type": "application/json", "paddle-signature": signature },
      body: raw,
    });
    expect(response.status).toBe(200);
    const after = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    const body = await after.json<{ plan: { id: string }; usage: { monthlyLimit: number; monthly: { limitUsdMicros: number } } }>();
    expect(body.plan.id).toBe("pro");
    expect(body.usage.monthly.limitUsdMicros).toBe(16_000_000);
    expect(body.usage.monthlyLimit).toBe(1600);
    const second = await SELF.fetch("https://learnlayer.test/v1/billing/checkout", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ interval: "month", plan: "plus" }),
    });
    expect(second.status).toBe(409);
  });

  it("ignores a Paddle event that is older than the state already applied", async () => {
    const tokens = await signIn("stale@example.com");
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    const userId = (await me.json<{ user: { id: string } }>()).user.id;
    const send = async (eventId: string, status: string, occurredAt: string) => {
      const raw = JSON.stringify({
        event_id: eventId,
        event_type: "subscription.updated",
        occurred_at: occurredAt,
        data: { id: "sub_stale", status, customer_id: "ctm_stale", custom_data: { user_id: userId }, items: [{ price: { id: "pri_plus_test" } }], billing_cycle: { interval: "month" }, current_billing_period: { ends_at: "2020-01-01T00:00:00Z" } },
      });
      const signature = await signPaddle(raw, "test-webhook-secret", Math.floor(Date.now() / 1000));
      return SELF.fetch("https://learnlayer.test/v1/paddle/webhook", { method: "POST", headers: { "content-type": "application/json", "paddle-signature": signature }, body: raw });
    };
    await send("evt_new", "canceled", "2026-10-26T10:00:00Z");
    const late = await send("evt_old", "active", "2026-10-26T09:00:00Z");
    expect(await late.json()).toMatchObject({ applied: false });
    const after = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    expect((await after.json<{ plan: { id: string } }>()).plan.id).toBe("free");
  });

  it("keeps the free plan after a signed transaction for some other Paddle product (ronda 2, A2)", async () => {
    const tokens = await signIn("other-product@example.com");
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    const userId = (await me.json<{ user: { id: string } }>()).user.id;
    for (const [eventId, type, id] of [["evt_a2_txn", "transaction.completed", "txn_a2"], ["evt_a2_sub", "subscription.activated", "sub_a2"]]) {
      const raw = JSON.stringify({
        event_id: eventId,
        event_type: type,
        data: { id, status: "active", customer_id: "ctm_a2", custom_data: { user_id: userId }, items: [{ price: { id: "pri_some_other_product" } }] },
      });
      const signature = await signPaddle(raw, "test-webhook-secret", Math.floor(Date.now() / 1000));
      const response = await SELF.fetch("https://learnlayer.test/v1/paddle/webhook", {
        method: "POST",
        headers: { "content-type": "application/json", "paddle-signature": signature },
        body: raw,
      });
      expect(await response.json()).toMatchObject({ ok: true, applied: false });
    }
    const after = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    expect((await after.json<{ plan: { id: string } }>()).plan.id).toBe("free");
  });

  it("forces Haiku for a free account that asks for Sonnet and records the cost", async () => {
    const tokens = await signIn("free-model@example.com");
    const response = await SELF.fetch("https://learnlayer.test/v1/chat/completions", {
      method: "POST",
      headers: {
        authorization: `Bearer ${tokens.accessToken}`,
        "content-type": "application/json",
        "x-learnlayer-area": "math",
        "x-learnlayer-route": "strong",
        "x-learnlayer-figure": "0",
      },
      body: JSON.stringify({ model: "anthropic/claude-sonnet-5.5", messages: [{ role: "user", content: "hi" }], max_tokens: 100 }),
    });
    expect(response.status).toBe(200);
    const upstream = JSON.parse(lastUpstream) as { model: string; reasoning: { max_tokens?: number } };
    expect(upstream.model).toBe("anthropic/claude-haiku-5.5");
    expect(upstream.reasoning.max_tokens).toBe(50);
    expect(response.headers.get("content-type")).toContain("application/json");

    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    const usage = (await me.json<{ usage: { monthlyRequests: number; monthlyCostUsdMicros: number } }>()).usage;
    expect(usage.monthlyRequests).toBe(1);
    expect(usage.monthlyCostUsdMicros).toBe(1000);
  });

  it("makes exactly one upstream call per request, buffered or streamed, with no retry or second pass", async () => {
    const tokens = await signIn("once@example.com");
    const before = upstreamCalls;
    const buffered = await chat(tokens.accessToken);
    expect(buffered.status).toBe(200);
    await buffered.text();
    expect(upstreamCalls - before).toBe(1);

    const streamed = await SELF.fetch("https://learnlayer.test/v1/chat/completions", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [], stream: true }),
    });
    await streamed.text();
    expect(upstreamCalls - before).toBe(2);

    // A request the gate refuses never reaches the upstream at all.
    const refused = await SELF.fetch("https://learnlayer.test/v1/chat/completions", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: "not json",
    });
    expect(refused.status).toBe(400);
    expect(upstreamCalls - before).toBe(2);
  });

  it("stops a free account on the monthly credit limit", async () => {
    const tokens = await signIn("quota@example.com");
    for (let i = 0; i < 2; i++) {
      const ok = await chat(tokens.accessToken);
      expect(ok.status).toBe(200);
    }
    const blocked = await chat(tokens.accessToken);
    expect(blocked.status).toBe(402);
    expect(await blocked.json()).toMatchObject({ error: { code: "quota_monthly" } });
  });

  it("does not give a fresh free month to an account erased and opened again (ronda 2, M1)", async () => {
    const email = "erase-again@example.com";
    const tokens = await signIn(email);
    for (let i = 0; i < 2; i++) expect((await chat(tokens.accessToken)).status).toBe(200);
    const erased = await SELF.fetch("https://learnlayer.test/v1/account/delete", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ confirm: email }),
    });
    expect(erased.status).toBe(200);
    const again = await signIn("Erase-Again+second@example.com");
    const blocked = await chat(again.accessToken);
    expect(blocked.status).toBe(402);
    expect(await blocked.json()).toMatchObject({ error: { code: "quota_monthly" } });
    const someoneElse = await signIn("fresh-mailbox@example.com");
    expect((await chat(someoneElse.accessToken)).status).toBe(200);
  });

  it("lets a continuation pass 10% over the monthly cap, but blocks a new one", async () => {
    const tokens = await signIn("cont@example.com");
    // FREE_MONTHLY_COST_MICROS=4800; Haiku estimate 3000, settle 1000.
    // After two settled calls (2000 used): continuation 2000+3000 <= 5280, fresh 2000+3000 > 4800.
    for (let i = 0; i < 2; i++) {
      expect((await chat(tokens.accessToken)).status).toBe(200);
    }
    const cont = await SELF.fetch("https://learnlayer.test/v1/chat/completions", {
      method: "POST",
      headers: {
        authorization: `Bearer ${tokens.accessToken}`,
        "content-type": "application/json",
        "x-learnlayer-continuation": "1",
      },
      body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [], max_tokens: 20 }),
    });
    expect(cont.status).toBe(200);
    const fresh = await chat(tokens.accessToken);
    expect(fresh.status).toBe(402);
    expect(await fresh.json()).toMatchObject({ error: { code: "quota_monthly" } });
  });

  it("passes a stream through and reads the usage chunk", async () => {
    const tokens = await signIn("stream@example.com");
    const response = await SELF.fetch("https://learnlayer.test/v1/chat/completions", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [], stream: true }),
    });
    expect(response.status).toBe(200);
    const text = await response.text();
    expect(text).toContain("Hi");
    expect(usageFromSSE(text)?.costUsdMicros).toBe(2000);
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    expect((await me.json<{ usage: { monthlyCostUsdMicros: number } }>()).usage.monthlyCostUsdMicros).toBe(2000);
  });

  it("counts a streamed request even when the client drops the connection", async () => {
    const tokens = await signIn("abort@example.com");
    const response = await SELF.fetch("https://learnlayer.test/v1/chat/completions", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [], stream: true }),
    });
    await response.body?.cancel();
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${tokens.accessToken}` } });
    expect((await me.json<{ usage: { monthlyRequests: number } }>()).usage.monthlyRequests).toBe(1);
  });

  // Ronda 2, A1: a stream the client cancels used to keep only the reservation (3000 micros for Haiku), whatever
  // OpenRouter billed, so quotas and the spend gate could be outrun by hanging up after the first byte.
  async function cancelAfterFirstChunk(accessToken: string, marker: string, extra = ""): Promise<void> {
    const response = await SELF.fetch("https://learnlayer.test/v1/chat/completions", {
      method: "POST",
      headers: { authorization: `Bearer ${accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [{ role: "user", content: marker + extra }], stream: true }),
    });
    expect(response.status).toBe(200);
    const reader = response.body!.getReader();
    await reader.read();
    await reader.cancel();
  }

  async function monthlyCost(accessToken: string, atLeast: number): Promise<number> {
    let cost = 0;
    for (let i = 0; i < 40; i++) {
      const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${accessToken}` } });
      cost = (await me.json<{ usage: { monthlyCostUsdMicros: number } }>()).usage.monthlyCostUsdMicros;
      if (cost >= atLeast) return cost;
      await new Promise((done) => setTimeout(done, 250));
    }
    return cost;
  }

  it("settles a cancelled stream at the cost OpenRouter reports for its generation", async () => {
    const tokens = await signIn("cancel-known@example.com");
    await cancelAfterFirstChunk(tokens.accessToken, "cancel-known-cost");
    expect(await monthlyCost(tokens.accessToken, 250_000)).toBe(250_000);
  }, 20_000);

  it("settles a cancelled stream at least at what its input costs when OpenRouter never reports it", async () => {
    const tokens = await signIn("cancel-unknown@example.com");
    // About 300 000 bytes of input: 100 000 tokens at Haiku's input price is 100 000 micros, far above the 3000 reserved.
    await cancelAfterFirstChunk(tokens.accessToken, "cancel-unknown-cost", "x".repeat(300_000));
    const cost = await monthlyCost(tokens.accessToken, 100_000);
    expect(cost).toBeGreaterThanOrEqual(100_000);
  }, 20_000);

  it("does not forward OpenRouter extras such as plugins or fallback models", async () => {
    const tokens = await signIn("extras@example.com");
    const response = await SELF.fetch("https://learnlayer.test/v1/chat/completions", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({
        model: "anthropic/claude-haiku-5.5",
        messages: [],
        plugins: [{ id: "web" }],
        models: ["anthropic/claude-sonnet-5.5"],
        route: "fallback",
      }),
    });
    expect(response.status).toBe(200);
    const upstream = JSON.parse(lastUpstream) as Record<string, unknown>;
    expect(upstream.plugins).toBeUndefined();
    expect(upstream.models).toBeUndefined();
    expect(upstream.route).toBeUndefined();
  });

  it("asks OpenRouter only for providers that keep no data, whatever the client sends (ronda 2, M6)", async () => {
    const tokens = await signIn("privacy@example.com");
    const send = (body: Record<string, unknown>) =>
      SELF.fetch("https://learnlayer.test/v1/chat/completions", {
        method: "POST",
        headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
        body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [], ...body }),
      });
    expect((await send({})).status).toBe(200);
    expect((JSON.parse(lastUpstream) as { provider?: unknown }).provider).toEqual({ data_collection: "deny" });

    const sneaky = await send({
      provider: { data_collection: "allow", order: ["DeepSeek"], only: ["DeepSeek"], ignore: ["Anthropic"], sort: "latency", allow_fallbacks: true },
    });
    expect(sneaky.status).toBe(200);
    expect((JSON.parse(lastUpstream) as { provider?: unknown }).provider).toEqual({ sort: "latency", allow_fallbacks: true, data_collection: "deny" });
  });

  it("refuses speech text beyond the character cap", async () => {
    const tokens = await signIn("speech@example.com");
    const response = await SELF.fetch("https://learnlayer.test/v1/audio/speech", {
      method: "POST",
      headers: { authorization: `Bearer ${tokens.accessToken}`, "content-type": "application/json" },
      body: JSON.stringify({ model: "elevenlabs/eleven-flash-v2.5", input: "a".repeat(5001), voice: "x" }),
    });
    expect(response.status).toBe(413);
  });

  it("trips the spend kill switch before calling the model", async () => {
    const tokens = await signIn("killed@example.com");
    const response = await SELF.fetch("https://learnlayer.test/v1/chat/completions", {
      method: "POST",
      headers: {
        authorization: `Bearer ${tokens.accessToken}`,
        "content-type": "application/json",
        "x-test-kill": "1",
      },
      body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [] }),
    });
    expect(response.status).toBe(503);
    expect(await response.json()).toMatchObject({ error: { code: "spend_kill" } });
  });
});

async function signIn(email: string): Promise<{ accessToken: string; refreshToken: string }> {
  await SELF.fetch("https://learnlayer.test/v1/auth/email/start", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email }),
  });
  const mailbox = await SELF.fetch(`https://learnlayer.test/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
  const { code } = await mailbox.json<{ code: string }>();
  const verified = await SELF.fetch("https://learnlayer.test/v1/auth/email/verify", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code, deviceName: "Test Mac" }),
  });
  return verified.json();
}

function chat(accessToken: string): Promise<Response> {
  return SELF.fetch("https://learnlayer.test/v1/chat/completions", {
    method: "POST",
    headers: { authorization: `Bearer ${accessToken}`, "content-type": "application/json" },
    body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [{ role: "user", content: "ping" }] }),
  });
}

void env;
