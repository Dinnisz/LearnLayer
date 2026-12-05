// Ronda 2, B3: an OpenRouter error reaches the client as a short LearnLayer error, never as OpenRouter's raw body.
import { fetchMock, SELF } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { upstreamFailure } from "../src/proxy";

const secret = "test-secret-test-secret-test-secret";
const testHeaders = { "x-test-token": secret, "content-type": "application/json" };
const base = "https://learnlayer.test";

const raw = (status: number, message: string) =>
  JSON.stringify({
    error: {
      code: status,
      message,
      metadata: { provider_name: "SomeProvider", raw: "{\"org\":\"org-internal-123\",\"detail\":\"key sk-live-should-not-leak\"}" },
    },
    user_id: "user_openrouter_account",
  });

const cases: Array<[string, number, string]> = [
  ["case-reasoning", 400, "Reasoning is mandatory for this endpoint and cannot be disabled."],
  ["case-key", 401, "No auth credentials found"],
  ["case-credit", 402, "Insufficient credits. This account only has 0.01 credits."],
  ["case-busy", 429, "Rate limit exceeded"],
  ["case-down", 500, "Internal Server Error"],
];

beforeAll(() => {
  fetchMock.activate();
  fetchMock.disableNetConnect();
  for (const [marker, status, message] of cases) {
    fetchMock
      .get("https://openrouter.ai")
      .intercept({ path: "/api/v1/chat/completions", method: "POST", body: (body: string) => body.includes(marker) })
      .reply(status, raw(status, message), { headers: { "content-type": "application/json" } })
      .persist();
  }
});

afterAll(() => fetchMock.deactivate());

beforeEach(async () => {
  expect((await SELF.fetch(`${base}/v1/test/reset`, { method: "POST", headers: testHeaders })).status).toBe(200);
});

async function signIn(email: string): Promise<string> {
  await SELF.fetch(`${base}/v1/auth/email/start`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ email }) });
  const mailbox = await SELF.fetch(`${base}/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
  const { code } = await mailbox.json<{ code: string }>();
  const verified = await SELF.fetch(`${base}/v1/auth/email/verify`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code, deviceName: "Test" }),
  });
  return (await verified.json<{ accessToken: string }>()).accessToken;
}

describe("upstream errors (ronda 2, B3)", () => {
  it("never passes OpenRouter's body through, and keeps what the app needs", async () => {
    const token = await signIn("upstream-errors@example.com");
    const ask = (marker: string) =>
      SELF.fetch(`${base}/v1/chat/completions`, {
        method: "POST",
        headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
        body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [{ role: "user", content: marker }] }),
      });
    const expected: Record<string, [number, string]> = {
      "case-reasoning": [400, "upstream_rejected"],
      "case-key": [503, "upstream_unavailable"],
      "case-credit": [503, "upstream_unavailable"],
      "case-busy": [429, "upstream_busy"],
      "case-down": [500, "upstream"],
    };
    for (const [marker, [status, code]] of Object.entries(expected)) {
      const response = await ask(marker);
      const text = await response.text();
      expect(response.status, marker).toBe(status);
      expect(JSON.parse(text), marker).toMatchObject({ error: { code } });
      for (const secretBit of ["metadata", "SomeProvider", "org-internal-123", "sk-live", "user_openrouter_account", "credits"]) {
        expect(text, `${marker} leaks ${secretBit}`).not.toContain(secretBit);
      }
    }
    // The app retries with reasoning on when it reads this message, so it must survive.
    const reasoning = await (await ask("case-reasoning")).json<{ error: { message: string } }>();
    expect(reasoning.error.message).toContain("Reasoning is mandatory");
  });

  it("keeps only a short, single-line message for requests the client can fix", () => {
    const long = upstreamFailure(400, JSON.stringify({ error: { message: `line one\nline two\u0000${"x".repeat(500)}` } }));
    expect(long.status).toBe(400);
    expect(long.message.length).toBeLessThanOrEqual(300);
    expect(long.message).not.toMatch(/[\n\u0000]/);
    expect(upstreamFailure(404, "not json")).toMatchObject({ status: 404, message: "The model refused this request." });
    expect(upstreamFailure(403, "{}").status).toBe(503);
    expect(upstreamFailure(504, "{}")).toMatchObject({ status: 504, code: "upstream" });
    expect(upstreamFailure(418, "{}")).toMatchObject({ status: 502, code: "upstream" });
  });
});
