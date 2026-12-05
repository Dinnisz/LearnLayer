import { fetchMock, SELF } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { buildUsageBreakdown } from "../src/admin";
import { usageFromJson } from "../src/pricing";
import { parseStep } from "../src/routing";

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
    .reply(
      200,
      JSON.stringify({
        choices: [{ message: { content: "ok" } }],
        usage: { prompt_tokens: 10, completion_tokens: 1, cost: 0.002, prompt_tokens_details: { cached_tokens: 8 } },
      }),
      { headers: { "content-type": "application/json" } },
    )
    .persist();
  fetchMock
    .get("https://openrouter.ai")
    .intercept({ path: "/api/v1/audio/speech", method: "POST" })
    .reply(503, JSON.stringify({ error: { message: "overloaded" } }), { headers: { "content-type": "application/json" } })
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
  return { cookie, csrf: "" };
}

async function appSignIn(email: string): Promise<{ accessToken: string }> {
  const verified = await SELF.fetch(`${base}/v1/auth/email/verify`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code: await code(email), deviceName: "Test Mac" }),
  });
  return verified.json();
}

function call(token: string, path: string, body: unknown, headers: Record<string, string> = {}): Promise<Response> {
  return SELF.fetch(`${base}${path}`, {
    method: "POST",
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json", ...headers },
    body: JSON.stringify(body),
  });
}

const ask = { model: "anthropic/claude-haiku-5.5", messages: [{ role: "user", content: "ping" }] };

describe("usage context in the admin panel", () => {
  it("splits calls by subject and step, counts cache hits and model errors", async () => {
    const admin = await webSignIn(ADMIN);
    // Free accounts fit one call each under the test bindings' monthly cap.
    const [a, b, c, d] = await Promise.all(["a", "b", "c", "d"].map((n) => appSignIn(`context-${n}@example.com`)));
    expect((await call(a.accessToken, "/v1/chat/completions", ask, { "x-learnlayer-area": "math", "x-learnlayer-step": "hint", "x-learnlayer-route": "fast" })).status).toBe(200);
    expect((await call(b.accessToken, "/v1/chat/completions", ask, { "x-learnlayer-area": "math", "x-learnlayer-step": "solution" })).status).toBe(200);
    expect((await call(c.accessToken, "/v1/chat/completions", ask, { "x-learnlayer-step": "nonsense" })).status).toBe(200);
    expect((await call(d.accessToken, "/v1/audio/speech", { model: "elevenlabs/eleven-flash-v2.5", input: "olá", voice: "x" })).status).toBe(503);

    const response = await SELF.fetch(`${base}/v1/admin/dashboard?days=7`, { headers: { cookie: admin.cookie } });
    const body = await response.json<{
      usage: {
        byArea: Array<{ key: string; requests: number }>;
        byStep: Array<{ key: string; requests: number }>;
        cache: { promptTokens: number; cachedTokens: number; hitPercent: number };
        errors: { total: number; byModel: Array<{ model: string; errors: number }>; byStatus: Array<{ status: number; count: number }> };
      };
    }>();
    expect(body.usage.byArea).toEqual([
      { key: "math", requests: 2, costUsdMicros: 4000 },
      { key: "unknown", requests: 1, costUsdMicros: 2000 },
    ]);
    expect(body.usage.byStep.map((s) => [s.key, s.requests]).sort()).toEqual([["hint", 1], ["solution", 1], ["unknown", 1]]);
    expect(body.usage.cache).toEqual({ promptTokens: 30, cachedTokens: 24, hitPercent: 80 });
    expect(body.usage.errors.total).toBe(1);
    expect(body.usage.errors.byModel).toEqual([{ model: "elevenlabs/eleven-flash-v2.5", errors: 1, ratePercent: 100 }]);
    expect(body.usage.errors.byStatus).toEqual([{ status: 503, count: 1 }]);
  });
});

describe("growth", () => {
  it("takes waitlist sign-ups and signed-in feedback, and shows both to the admin", async () => {
    const join = (email: string) => SELF.fetch(`${base}/v1/waitlist`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ email, source: "tiktok", locale: "pt" }) });
    expect((await join("Fila@Example.com")).status).toBe(200);
    expect((await join("fila@example.com")).status).toBe(200); // same answer for a repeat
    expect((await join("not-an-email")).status).toBe(400);

    expect((await SELF.fetch(`${base}/v1/feedback`, { method: "POST", body: JSON.stringify({ message: "hi" }) })).status).toBe(401);
    const student = await appSignIn("voice@example.com");
    expect((await call(student.accessToken, "/v1/feedback", { message: "  " })).status).toBe(400);
    expect((await call(student.accessToken, "/v1/feedback", { message: "As pistas ajudam muito", rating: 5, context: "app:hint" })).status).toBe(200);
    expect((await call(student.accessToken, "/v1/feedback", { message: "Lento hoje", rating: 9, context: "<script>" })).status).toBe(200);

    const admin = await webSignIn(ADMIN);
    const growth = await (await SELF.fetch(`${base}/v1/admin/growth`, { headers: { cookie: admin.cookie } })).json<{
      waitlist: { total: number; last30d: number; latest: Array<{ email: string; source: string }> };
      feedback: { averageRating: number; latest: Array<{ email: string; message: string; rating: number | null; context: string | null }> };
    }>();
    expect(growth.waitlist).toMatchObject({ total: 1, last30d: 1, latest: [{ email: "fila@example.com", source: "tiktok" }] });
    expect(growth.feedback.averageRating).toBe(5);
    expect(growth.feedback.latest.map((f) => [f.message, f.rating, f.context]).sort()).toEqual([
      ["As pistas ajudam muito", 5, "app:hint"],
      ["Lento hoje", null, null],
    ]);
    expect(growth.feedback.latest[0].email).toBe("voice@example.com");
    expect((await SELF.fetch(`${base}/v1/admin/growth`)).status).toBe(404);
  });
});

describe("parsers", () => {
  it("reads cached tokens and the lesson step", () => {
    expect(usageFromJson({ prompt_tokens: 5, prompt_tokens_details: { cached_tokens: 3 } })?.cachedTokens).toBe(3);
    expect(usageFromJson({ prompt_tokens: 5 })?.cachedTokens).toBe(0);
    expect(parseStep(" Hint ")).toBe("hint");
    expect(parseStep("drop table")).toBeNull();
  });

  it("gives an error rate per model against its successful calls", () => {
    const out = buildUsageBreakdown(
      [],
      [{ day: "2026-11-15", model: "m", status: 429, count: 1 }],
      [{ model: "m", kind: "chat", requests: 3 }],
      ["2026-11-14", "2026-11-15"],
    );
    expect(out.errors.byModel).toEqual([{ model: "m", errors: 1, ratePercent: 25 }]);
    expect(out.errors.byDay).toEqual([{ day: "2026-11-14", count: 0 }, { day: "2026-11-15", count: 1 }]);
    expect(out.cache.hitPercent).toBeNull();
  });
});
