// Ronda 2, B10: a body is only read as JSON when the request says so, so another site can't post a login.
import { SELF } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { isJsonContentType } from "../src/app";

const secret = "test-secret-test-secret-test-secret";
const testHeaders = { "x-test-token": secret, "content-type": "application/json" };
const base = "https://learnlayer.test";

beforeEach(async () => {
  expect((await SELF.fetch(`${base}/v1/test/reset`, { method: "POST", headers: testHeaders })).status).toBe(200);
});

async function code(email: string): Promise<string> {
  await SELF.fetch(`${base}/v1/auth/email/start`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ email }) });
  const mailbox = await SELF.fetch(`${base}/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
  return (await mailbox.json<{ code: string }>()).code;
}

describe("JSON bodies need a JSON content type (ronda 2, B10)", () => {
  it("does not sign in from a text/plain or form body, the kind another site can send without asking", async () => {
    const email = "csrf-login@example.com";
    const body = JSON.stringify({ email, code: await code(email) });
    for (const type of ["text/plain", "text/plain;charset=UTF-8", "application/x-www-form-urlencoded", "multipart/form-data; boundary=x"]) {
      const response = await SELF.fetch(`${base}/v1/auth/web/email/verify`, { method: "POST", headers: { "content-type": type }, body });
      expect(response.status, type).not.toBe(200);
      expect(response.headers.getSetCookie?.() ?? [], type).toEqual([]);
    }
    const plainNoType = await SELF.fetch(`${base}/v1/auth/web/email/verify`, { method: "POST", body });
    expect(plainNoType.status).not.toBe(200);

    const real = await SELF.fetch(`${base}/v1/auth/web/email/verify`, { method: "POST", headers: { "content-type": "application/json; charset=utf-8" }, body });
    expect(real.status).toBe(200);
    expect((real.headers.getSetCookie?.() ?? []).some((cookie) => cookie.startsWith("ll_session="))).toBe(true);
  });

  it("recognises JSON media types only", () => {
    expect(isJsonContentType("application/json")).toBe(true);
    expect(isJsonContentType("Application/JSON; charset=utf-8")).toBe(true);
    expect(isJsonContentType("application/vnd.api+json")).toBe(true);
    expect(isJsonContentType("text/plain")).toBe(false);
    expect(isJsonContentType("text/json")).toBe(false);
    expect(isJsonContentType("application/x-www-form-urlencoded")).toBe(false);
    expect(isJsonContentType(undefined)).toBe(false);
  });
});
