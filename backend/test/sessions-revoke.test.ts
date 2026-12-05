// Ronda 2, B13: "sign out everywhere" ends every computer and every browser of the account.
import { SELF } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";

const secret = "test-secret-test-secret-test-secret";
const testHeaders = { "x-test-token": secret, "content-type": "application/json" };
const base = "https://learnlayer.test";
const json = { "content-type": "application/json" };

beforeEach(async () => {
  expect((await SELF.fetch(`${base}/v1/test/reset`, { method: "POST", headers: testHeaders })).status).toBe(200);
});

async function code(email: string): Promise<string> {
  await SELF.fetch(`${base}/v1/auth/email/start`, { method: "POST", headers: json, body: JSON.stringify({ email }) });
  const mailbox = await SELF.fetch(`${base}/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
  return (await mailbox.json<{ code: string }>()).code;
}

async function appSignIn(email: string, deviceName: string): Promise<{ accessToken: string; refreshToken: string }> {
  const verified = await SELF.fetch(`${base}/v1/auth/email/verify`, {
    method: "POST",
    headers: json,
    body: JSON.stringify({ email, code: await code(email), deviceName }),
  });
  return verified.json();
}

async function webSignIn(email: string): Promise<{ cookie: string; csrf: string }> {
  const verified = await SELF.fetch(`${base}/v1/auth/web/email/verify`, { method: "POST", headers: json, body: JSON.stringify({ email, code: await code(email) }) });
  const cookie = (verified.headers.getSetCookie?.() ?? []).map((c) => c.split(";")[0]).join("; ");
  const csrf = decodeURIComponent(cookie.split("; ").find((p) => p.startsWith("ll_csrf="))?.slice(8) ?? "");
  return { cookie, csrf };
}

describe("sign out everywhere (ronda 2, B13)", () => {
  it("ends every app device and every site session of the account, and nothing of other accounts", async () => {
    const email = "everywhere@example.com";
    const mac = await appSignIn(email, "Mac");
    const pc = await appSignIn(email, "PC");
    const browser = await webSignIn(email);
    const someoneElse = await appSignIn("bystander@example.com", "Mac");

    const done = await SELF.fetch(`${base}/v1/account/sessions/revoke-all`, { method: "POST", headers: { ...json, authorization: `Bearer ${mac.accessToken}` }, body: "{}" });
    expect(done.status).toBe(200);
    expect(await done.json()).toMatchObject({ ok: true, devices: 2, webSessions: 1 });

    for (const token of [mac.accessToken, pc.accessToken]) {
      expect((await SELF.fetch(`${base}/v1/me`, { headers: { authorization: `Bearer ${token}` } })).status).toBe(401);
    }
    for (const refreshToken of [mac.refreshToken, pc.refreshToken]) {
      expect((await SELF.fetch(`${base}/v1/auth/refresh`, { method: "POST", headers: json, body: JSON.stringify({ refreshToken }) })).status).toBe(401);
    }
    expect((await SELF.fetch(`${base}/v1/me`, { headers: { cookie: browser.cookie } })).status).toBe(401);
    expect((await SELF.fetch(`${base}/v1/me`, { headers: { authorization: `Bearer ${someoneElse.accessToken}` } })).status).toBe(200);
  });

  it("needs the CSRF token from a browser", async () => {
    const browser = await webSignIn("csrf-everywhere@example.com");
    const forged = await SELF.fetch(`${base}/v1/account/sessions/revoke-all`, { method: "POST", headers: { ...json, cookie: browser.cookie }, body: "{}" });
    expect(forged.status).toBe(403);
    const real = await SELF.fetch(`${base}/v1/account/sessions/revoke-all`, {
      method: "POST",
      headers: { ...json, cookie: browser.cookie, "x-csrf-token": browser.csrf },
      body: "{}",
    });
    expect(await real.json()).toMatchObject({ ok: true, webSessions: 1 });
    expect((await SELF.fetch(`${base}/v1/me`, { headers: { cookie: browser.cookie } })).status).toBe(401);
  });
});
