import { env, fetchMock, SELF } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { bytesToBase64Url } from "../src/crypto";
import { pkceChallenge } from "../src/pkce";
import type { Env } from "../src/types";

declare module "cloudflare:test" {
  interface ProvidedEnv extends Env {}
}

const secret = "test-secret-test-secret-test-secret";
const testHeaders = { "x-test-token": secret, "content-type": "application/json" };
const clientId = "123-abc.apps.googleusercontent.com";
const servicesId = "si.learnlayer.web";
const bundleId = "si.learnlayer.LearnLayer";

let privateKey: CryptoKey;
let publicJwk: JsonWebKey & { kid?: string; alg?: string; use?: string };
let googleIdToken = "";

beforeAll(async () => {
  env.GOOGLE_CLIENT_ID = clientId;
  env.GOOGLE_CLIENT_SECRET = "google-test-secret";
  env.APPLE_SERVICES_ID = servicesId;
  env.APPLE_BUNDLE_ID = bundleId;
  env.APPLE_TEAM_ID = "WAQNK4TSVG";
  env.SITE_ORIGIN = "https://learnlayer.test";
  const generated = await crypto.subtle.generateKey(
    { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
    true,
    ["sign", "verify"],
  );
  if (!("privateKey" in generated)) throw new Error("expected a key pair");
  privateKey = generated.privateKey;
  const exported = await crypto.subtle.exportKey("jwk", generated.publicKey);
  if (exported instanceof ArrayBuffer) throw new Error("expected a jwk");
  publicJwk = { ...exported, kid: "test-1", alg: "RS256", use: "sig" };
  fetchMock.activate();
  fetchMock.disableNetConnect();
  const jwks = () => JSON.stringify({ keys: [publicJwk] });
  fetchMock.get("https://www.googleapis.com").intercept({ path: "/oauth2/v3/certs" }).reply(200, jwks, { headers: { "content-type": "application/json" } }).persist();
  fetchMock.get("https://appleid.apple.com").intercept({ path: "/auth/keys" }).reply(200, jwks, { headers: { "content-type": "application/json" } }).persist();
  fetchMock
    .get("https://oauth2.googleapis.com")
    .intercept({ path: "/token", method: "POST" })
    .reply(200, () => JSON.stringify({ id_token: googleIdToken, token_type: "Bearer" }), { headers: { "content-type": "application/json" } })
    .persist();
});

afterAll(() => {
  fetchMock.deactivate();
});

beforeEach(async () => {
  const response = await SELF.fetch("https://learnlayer.test/v1/test/reset", { method: "POST", headers: testHeaders });
  expect(response.status).toBe(200);
});

describe("provider tokens", () => {
  it("matches the RFC 7636 S256 vector", async () => {
    const challenge = await pkceChallenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk");
    expect(challenge).toBe("E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM");
  });

  it("links Apple and Google to the email-code user and rejects replay, expiry, and a bad audience", async () => {
    const email = "ada@example.com";
    const first = await signIn(email);
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { authorization: `Bearer ${first.accessToken}` } });
    const userId = (await me.json<{ user: { id: string; name: string | null } }>()).user.id;

    const apple = await postIdentity("apple", { sub: "apple-ada", email, nonce: "nonce-ada", name: "Ada Lovelace" });
    expect(apple.status).toBe(200);
    const appleBody = await apple.json<{ accessToken: string; refreshToken: string; user: { id: string; name: string | null } }>();
    expect(appleBody.user.id).toBe(userId);
    expect(appleBody.user.name).toBe("Ada Lovelace");
    expect(appleBody.refreshToken).toBeTruthy();

    const again = await postIdentity("apple", { sub: "apple-ada", email, nonce: "nonce-ada", name: "Someone Else" });
    expect(again.status).toBe(401);
    expect(await again.json()).toMatchObject({ error: { code: "replayed" } });

    const renamed = await postIdentity("apple", { sub: "apple-ada", email, nonce: "nonce-ada-2", name: "Someone Else" });
    expect(renamed.status).toBe(200);
    expect((await renamed.json<{ user: { name: string | null } }>()).user.name).toBe("Ada Lovelace");

    const noEmail = await postIdentity("apple", { sub: "apple-ada", nonce: "nonce-ada-3" });
    expect(noEmail.status).toBe(200);
    expect((await noEmail.json<{ user: { id: string } }>()).user.id).toBe(userId);

    const google = await postIdentity("google", { sub: "google-ada", email, nonce: "nonce-g", aud: clientId, iss: "https://accounts.google.com" });
    expect(google.status).toBe(200);
    expect((await google.json<{ user: { id: string } }>()).user.id).toBe(userId);

    const expired = await postIdentity("apple", { sub: "apple-old", email: "old@example.com", nonce: "nonce-old", exp: Math.floor(Date.now() / 1000) - 120 });
    expect(expired.status).toBe(401);
    expect(await expired.json()).toMatchObject({ error: { code: "expired" } });

    const wrongAud = await postIdentity("apple", { sub: "apple-aud", email: "aud@example.com", nonce: "nonce-aud", aud: "com.other.app" });
    expect(wrongAud.status).toBe(401);
    expect(await wrongAud.json()).toMatchObject({ error: { code: "bad_token" } });

    const unverified = await postIdentity("google", {
      sub: "google-unverified",
      email: "new@example.com",
      nonce: "nonce-unverified",
      aud: clientId,
      iss: "https://accounts.google.com",
      email_verified: false,
    });
    expect(unverified.status).toBe(401);
    expect(await unverified.json()).toMatchObject({ error: { code: "unverified_email" } });

    const relay = await postIdentity("apple", {
      sub: "apple-relay",
      email: "xyz@privaterelay.appleid.com",
      nonce: "nonce-relay",
    });
    expect(relay.status).toBe(200);
    const relayUser = (await relay.json<{ user: { id: string; email: string } }>()).user;
    expect(relayUser.email).toBe("xyz@privaterelay.appleid.com");
    expect(relayUser.id).not.toBe(userId);
  });
});

describe("browser sign-in", () => {
  it("gives opening Google its own limit and sends a limited browser back to the sign-in page", async () => {
    const ip = "203.0.113.77";
    const start = (accept: string) =>
      SELF.fetch(
        `https://learnlayer.test/v1/auth/google/start?lang=en&code_challenge=${"a".repeat(43)}&app_state=state-value-12345678&redirect_uri=${encodeURIComponent("learnlayer://auth/callback")}`,
        { redirect: "manual", headers: { "cf-connecting-ip": ip, accept } },
      );
    // The code-by-email limit (AUTH_PER_HOUR, 100 here) no longer caps the provider start: it allows four times as many.
    for (let batch = 0; batch < 8; batch++) {
      const answers = await Promise.all(Array.from({ length: 50 }, () => start("text/html")));
      for (const answer of answers) {
        expect(answer.status).toBe(302);
        expect(new URL(answer.headers.get("location") ?? "").origin).toBe("https://accounts.google.com");
      }
    }
    const limited = await start("text/html");
    expect(limited.status).toBe(302);
    const back = new URL(limited.headers.get("location") ?? "", "https://learnlayer.test");
    expect(back.pathname).toBe("/en/login");
    expect(back.searchParams.get("error")).toBe("rate_limited");
    expect(back.searchParams.get("code_challenge")).toBe("a".repeat(43));
    expect(back.searchParams.get("redirect_uri")).toBe("learnlayer://auth/callback");
    const api = await start("application/json");
    expect(api.status).toBe(429);
    // The e-mail code from the same network is still allowed.
    const email = await SELF.fetch("https://learnlayer.test/v1/auth/email/start", {
      method: "POST",
      headers: { "content-type": "application/json", "cf-connecting-ip": ip },
      body: JSON.stringify({ email: "same-network@example.com" }),
    });
    expect(email.status).toBe(200);
  });

  it("verifies a Google code, sets a web session, and opens the app with a one-time code", async () => {
    const verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk";
    const challenge = await pkceChallenge(verifier);
    const start = await SELF.fetch(
      `https://learnlayer.test/v1/auth/google/start?lang=en&next=/en/account&code_challenge=${challenge}&app_state=app-state-value-1&redirect_uri=${encodeURIComponent("learnlayer://auth/callback")}`,
      { redirect: "manual" },
    );
    expect(start.status).toBe(302);
    const authorize = new URL(start.headers.get("location") ?? "");
    expect(authorize.origin).toBe("https://accounts.google.com");
    expect(authorize.searchParams.get("client_id")).toBe(clientId);
    expect(authorize.searchParams.get("code_challenge_method")).toBe("S256");
    const nonce = authorize.searchParams.get("nonce") ?? "";
    const state = authorize.searchParams.get("state") ?? "";
    googleIdToken = await signJwt({
      iss: "https://accounts.google.com",
      aud: clientId,
      sub: "google-browser",
      email: "browser@example.com",
      email_verified: true,
      nonce,
      name: "Browser Ada",
    });
    const callback = await SELF.fetch(
      `https://learnlayer.test/v1/auth/google/callback?code=auth-code&state=${encodeURIComponent(state)}`,
      { redirect: "manual" },
    );
    expect(callback.status).toBe(302);
    const back = new URL(callback.headers.get("location") ?? "");
    expect(back.protocol).toBe("learnlayer:");
    expect(back.searchParams.get("state")).toBe("app-state-value-1");
    const code = back.searchParams.get("code") ?? "";
    const jar = cookieHeader(callback);
    expect(jar).toContain("ll_session=");
    expect(jar).toContain("ll_csrf=");
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { cookie: jar } });
    expect(me.status).toBe(200);
    expect((await me.json<{ user: { email: string; name: string | null } }>()).user).toMatchObject({
      email: "browser@example.com",
      name: "Browser Ada",
    });

    const exchanged = await SELF.fetch("https://learnlayer.test/v1/auth/app/token", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ code, codeVerifier: verifier, deviceName: "Test Mac" }),
    });
    expect(exchanged.status).toBe(200);
    const tokens = await exchanged.json<{ accessToken: string; refreshToken: string }>();
    expect(tokens.refreshToken).toBeTruthy();
    const reused = await SELF.fetch("https://learnlayer.test/v1/auth/app/token", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ code, codeVerifier: verifier, deviceName: "Test Mac" }),
    });
    expect(reused.status).toBe(401);
    expect(await reused.json()).toMatchObject({ error: { code: "replayed" } });

    const csrf = readCookie(jar, "ll_csrf");
    const denied = await SELF.fetch("https://learnlayer.test/v1/auth/logout", { method: "POST", headers: { cookie: jar } });
    expect(denied.status).toBe(403);
    const loggedOut = await SELF.fetch("https://learnlayer.test/v1/auth/logout", {
      method: "POST",
      headers: { cookie: jar, "x-csrf-token": csrf },
    });
    expect(loggedOut.status).toBe(200);
    const after = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { cookie: jar } });
    expect(after.status).toBe(401);
  });

  it("accepts Apple’s form post, including a private name only the first time", async () => {
    const start = await SELF.fetch("https://learnlayer.test/v1/auth/apple/start?lang=pt&next=/account", { redirect: "manual" });
    expect(start.status).toBe(302);
    const authorize = new URL(start.headers.get("location") ?? "");
    expect(authorize.origin).toBe("https://appleid.apple.com");
    expect(authorize.searchParams.get("client_id")).toBe(servicesId);
    expect(authorize.searchParams.get("response_mode")).toBe("form_post");
    const nonce = authorize.searchParams.get("nonce") ?? "";
    const state = authorize.searchParams.get("state") ?? "";
    const token = await signJwt({
      iss: "https://appleid.apple.com",
      aud: servicesId,
      sub: "apple-browser",
      email: "relay@privaterelay.appleid.com",
      email_verified: "true",
      nonce,
    });
    const body = new URLSearchParams({
      state,
      id_token: token,
      code: "apple-code",
      user: JSON.stringify({ name: { firstName: "Ada", lastName: "Lovelace" }, email: "relay@privaterelay.appleid.com" }),
    });
    const callback = await SELF.fetch("https://learnlayer.test/v1/auth/apple/callback", {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body,
      redirect: "manual",
    });
    expect(callback.status).toBe(302);
    expect(callback.headers.get("location")).toBe("/account");
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { cookie: cookieHeader(callback) } });
    const account = await me.json<{ user: { email: string; name: string | null } }>();
    expect(account.user.email).toBe("relay@privaterelay.appleid.com");
    expect(account.user.name).toBe("Ada Lovelace");
  });

  it("rejects a PKCE verifier that does not match the challenge", async () => {
    const email = "pkce@example.com";
    await startEmail(email);
    const code = await mailbox(email);
    const challenge = await pkceChallenge("a".repeat(43));
    const verified = await SELF.fetch("https://learnlayer.test/v1/auth/web/email/verify", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        email,
        code,
        codeChallenge: challenge,
        appState: "app-state-pkce-1",
        redirectUri: "learnlayer://auth/callback",
      }),
    });
    expect(verified.status).toBe(200);
    const redirect = new URL((await verified.json<{ redirect: string }>()).redirect);
    const appCode = redirect.searchParams.get("code") ?? "";
    const wrong = await SELF.fetch("https://learnlayer.test/v1/auth/app/token", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ code: appCode, codeVerifier: "b".repeat(43), deviceName: "Test Mac" }),
    });
    expect(wrong.status).toBe(401);
  });

  it("deletes the account after the email is confirmed and keeps checkout behind the session", async () => {
    const email = "gone@example.com";
    await startEmail(email);
    const code = await mailbox(email);
    const verified = await SELF.fetch("https://learnlayer.test/v1/auth/web/email/verify", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email, code }),
    });
    const jar = cookieHeader(verified);
    const csrf = readCookie(jar, "ll_csrf");
    const year = await SELF.fetch("https://learnlayer.test/v1/billing/checkout", {
      method: "POST",
      headers: { cookie: jar, "content-type": "application/json", "x-csrf-token": csrf },
      body: JSON.stringify({ interval: "year" }),
    });
    expect(year.status).toBe(409);
    const month = await SELF.fetch("https://learnlayer.test/v1/billing/checkout", {
      method: "POST",
      headers: { cookie: jar, "content-type": "application/json", "x-csrf-token": csrf },
      body: JSON.stringify({ interval: "month" }),
    });
    expect(month.status).toBe(200);
    const portal = await SELF.fetch("https://learnlayer.test/v1/billing/portal", {
      method: "POST",
      headers: { cookie: jar, "x-csrf-token": csrf },
    });
    expect(portal.status).toBe(409);
    const removed = await SELF.fetch("https://learnlayer.test/v1/account/delete", {
      method: "POST",
      headers: { cookie: jar, "content-type": "application/json", "x-csrf-token": csrf },
      body: JSON.stringify({ confirm: email }),
    });
    expect(removed.status).toBe(200);
    const me = await SELF.fetch("https://learnlayer.test/v1/me", { headers: { cookie: jar } });
    expect(me.status).toBe(401);
  });

  it("locks CORS to the configured site origin", async () => {
    const allowed = await SELF.fetch("https://learnlayer.test/v1/auth/providers", { headers: { origin: "https://learnlayer.test" } });
    expect(allowed.headers.get("access-control-allow-origin")).toBe("https://learnlayer.test");
    expect(allowed.headers.get("access-control-allow-credentials")).toBe("true");
    const blocked = await SELF.fetch("https://learnlayer.test/v1/auth/providers", { headers: { origin: "https://evil.example" } });
    expect(blocked.headers.get("access-control-allow-origin")).toBeNull();
  });
});

async function postIdentity(
  provider: "apple" | "google",
  input: { sub: string; email?: string; nonce: string; name?: string; aud?: string; iss?: string; exp?: number; email_verified?: boolean | string },
) {
  const token = await signJwt({
    iss: input.iss ?? "https://appleid.apple.com",
    aud: input.aud ?? (provider === "google" ? clientId : bundleId),
    sub: input.sub,
    email: input.email,
    email_verified: input.email_verified ?? true,
    nonce: input.nonce,
    exp: input.exp,
  });
  return SELF.fetch(`https://learnlayer.test/v1/auth/${provider}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ identityToken: token, nonce: input.nonce, name: input.name, deviceName: "Test Mac" }),
  });
}

async function signJwt(payload: Record<string, unknown>): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const full = { iat: now, exp: now + 600, ...payload };
  if (full.exp === undefined) full.exp = now + 600;
  const header = b64(new TextEncoder().encode(JSON.stringify({ alg: "RS256", kid: "test-1", typ: "JWT" })));
  const body = b64(new TextEncoder().encode(JSON.stringify(full)));
  const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", privateKey, new TextEncoder().encode(`${header}.${body}`)));
  return `${header}.${body}.${b64(signature)}`;
}

function b64(bytes: Uint8Array): string {
  return bytesToBase64Url(bytes);
}

async function startEmail(email: string) {
  const response = await SELF.fetch("https://learnlayer.test/v1/auth/email/start", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email }),
  });
  expect(response.status).toBe(200);
}

async function mailbox(email: string): Promise<string> {
  const response = await SELF.fetch(`https://learnlayer.test/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
  const body = await response.json<{ code: string }>();
  return body.code;
}

async function signIn(email: string): Promise<{ accessToken: string }> {
  await startEmail(email);
  const code = await mailbox(email);
  const verified = await SELF.fetch("https://learnlayer.test/v1/auth/email/verify", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code, deviceName: "Test Mac" }),
  });
  expect(verified.status).toBe(200);
  return verified.json();
}

function cookieHeader(response: Response): string {
  const list = response.headers.getSetCookie?.() ?? [];
  return list.map((cookie) => cookie.split(";")[0]).join("; ");
}

function readCookie(header: string, name: string): string {
  const piece = header.split("; ").find((part) => part.startsWith(`${name}=`));
  return piece ? decodeURIComponent(piece.slice(name.length + 1)) : "";
}
