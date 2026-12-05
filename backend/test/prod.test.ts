import { fetchMock, SELF } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { signPaddle } from "../src/crypto";
import { MemoryRepo } from "../src/db/memory";
import { canonicalEmail } from "../src/email";
import { cancelSubscription, paddleAllowed } from "../src/paddle";
import { isBase64 } from "../src/prod";
import type { Env, UsageEntry } from "../src/types";

const secret = "test-secret-test-secret-test-secret";
const testHeaders = { "x-test-token": secret, "content-type": "application/json" };
const base = "https://learnlayer.test";

beforeAll(() => {
  fetchMock.activate();
  fetchMock.disableNetConnect();
  fetchMock
    .get("https://openrouter.ai")
    .intercept({ path: "/api/v1/chat/completions", method: "POST" })
    .reply(200, JSON.stringify({ choices: [{ message: { content: "ok" } }], usage: { prompt_tokens: 1, completion_tokens: 1, cost: 0.001 } }), {
      headers: { "content-type": "application/json" },
    })
    .persist();
});

afterAll(() => fetchMock.deactivate());

beforeEach(async () => {
  const response = await SELF.fetch(`${base}/v1/test/reset`, { method: "POST", headers: testHeaders });
  expect(response.status).toBe(200);
});

async function signIn(email: string, deviceName = "Test Mac"): Promise<{ accessToken: string; refreshToken: string; user: { id: string } }> {
  await SELF.fetch(`${base}/v1/auth/email/start`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ email }) });
  const mailbox = await SELF.fetch(`${base}/v1/test/mailbox?email=${encodeURIComponent(email)}`, { headers: testHeaders });
  const { code } = await mailbox.json<{ code: string }>();
  const verified = await SELF.fetch(`${base}/v1/auth/email/verify`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ email, code, deviceName }),
  });
  return verified.json();
}

function authed(token: string, path: string, init: RequestInit = {}): Promise<Response> {
  return SELF.fetch(`${base}${path}`, {
    ...init,
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json", ...(init.headers ?? {}) },
  });
}

function chat(token: string): Promise<Response> {
  return authed(token, "/v1/chat/completions", {
    method: "POST",
    body: JSON.stringify({ model: "anthropic/claude-haiku-5.5", messages: [{ role: "user", content: "ping" }] }),
  });
}

describe("email alias normalisation", () => {
  it("folds gmail dots, googlemail and +tags, keeps other domains' dots", () => {
    expect(canonicalEmail("A.Da+exam@GoogleMail.com")).toBe("ada@gmail.com");
    expect(canonicalEmail("ada+1@example.com")).toBe("ada@example.com");
    expect(canonicalEmail("a.da@example.com")).toBe("a.da@example.com");
    expect(canonicalEmail("+x@example.com")).toBe("+x@example.com");
  });

  it("shares one free quota across aliases of one mailbox", async () => {
    const first = await signIn("a.da+one@gmail.com");
    expect((await chat(first.accessToken)).status).toBe(200);
    expect((await chat(first.accessToken)).status).toBe(200);
    const alias = await signIn("ada@gmail.com");
    const blocked = await chat(alias.accessToken);
    expect(blocked.status).toBe(402);
    expect(await blocked.json()).toMatchObject({ error: { code: "quota_monthly" } });
  });
});

describe("health", () => {
  it("reports readiness with a database check", async () => {
    const response = await SELF.fetch(`${base}/health/ready`);
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ ok: true, db: "ok" });
  });
});

describe("devices and sessions", () => {
  it("lists devices and revoking one kills its access and refresh tokens", async () => {
    const mac = await signIn("dev@example.com", "Mac A");
    const other = await signIn("dev@example.com", "Mac B");
    const listed = await authed(mac.accessToken, "/v1/devices");
    const { devices } = await listed.json<{ devices: Array<{ id: string; name: string; current: boolean; revoked: boolean }> }>();
    expect(devices.map((d) => d.name).sort()).toEqual(["Mac A", "Mac B"]);
    const target = devices.find((d) => d.name === "Mac B")!;
    expect(devices.find((d) => d.name === "Mac A")!.current).toBe(true);

    const revoked = await authed(mac.accessToken, `/v1/devices/${target.id}/revoke`, { method: "POST" });
    expect(revoked.status).toBe(200);
    expect((await authed(other.accessToken, "/v1/me")).status).toBe(401);
    const refreshed = await SELF.fetch(`${base}/v1/auth/refresh`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ refreshToken: other.refreshToken }),
    });
    expect(refreshed.status).toBe(401);
    expect((await authed(mac.accessToken, "/v1/me")).status).toBe(200);
  });

  it("can't revoke someone else's device", async () => {
    const ada = await signIn("ada@example.com");
    const bob = await signIn("bob@example.com");
    const { devices } = await (await authed(bob.accessToken, "/v1/devices")).json<{ devices: Array<{ id: string }> }>();
    const response = await authed(ada.accessToken, `/v1/devices/${devices[0].id}/revoke`, { method: "POST" });
    expect(response.status).toBe(404);
    expect((await authed(bob.accessToken, "/v1/me")).status).toBe(200);
  });
});

describe("consents", () => {
  it("stores the accepted versions with a timestamp and refuses stale ones", async () => {
    const { accessToken } = await signIn("consent@example.com");
    const before = await (await authed(accessToken, "/v1/account/consents")).json<{ upToDate: boolean; current: { terms: string; privacy: string } }>();
    expect(before.upToDate).toBe(false);
    const stale = await authed(accessToken, "/v1/account/consents", { method: "POST", body: JSON.stringify({ terms: "1999-01" }) });
    expect(stale.status).toBe(409);
    const ok = await authed(accessToken, "/v1/account/consents", { method: "POST", body: JSON.stringify(before.current) });
    expect(ok.status).toBe(200);
    const after = await (await authed(accessToken, "/v1/account/consents")).json<{ upToDate: boolean; consents: Array<{ acceptedAt: string }> }>();
    expect(after.upToDate).toBe(true);
    expect(after.consents).toHaveLength(2);
    expect(Number.isNaN(Date.parse(after.consents[0].acceptedAt))).toBe(false);
  });
});

describe("encrypted memory sync", () => {
  const blob = (expectedVersion: number, ciphertext = "AAAA") => ({ expectedVersion, keyVersion: 1, nonce: "bm9uY2Vub25jZQ==", ciphertext });

  it("stores ciphertext with optimistic versions and rejects conflicts", async () => {
    const { accessToken } = await signIn("mem@example.com");
    const first = await authed(accessToken, "/v1/memory/blobs/concepts", { method: "PUT", body: JSON.stringify(blob(0)) });
    expect(await first.json()).toEqual({ ok: true, version: 1 });
    const second = await authed(accessToken, "/v1/memory/blobs/concepts", { method: "PUT", body: JSON.stringify(blob(1, "BBBB")) });
    expect(await second.json()).toEqual({ ok: true, version: 2 });
    const conflict = await authed(accessToken, "/v1/memory/blobs/concepts", { method: "PUT", body: JSON.stringify(blob(1, "CCCC")) });
    expect(conflict.status).toBe(409);
    expect(await conflict.json()).toMatchObject({ currentVersion: 2 });
    const listed = await (await authed(accessToken, "/v1/memory/blobs")).json<{ blobs: Array<{ id: string; version: number; ciphertext: string }> }>();
    expect(listed.blobs).toEqual([expect.objectContaining({ id: "concepts", version: 2, ciphertext: "BBBB" })]);
  });

  it("refuses plaintext, bad ids and oversized blobs", async () => {
    const { accessToken } = await signIn("mem2@example.com");
    const plain = await authed(accessToken, "/v1/memory/blobs/x", { method: "PUT", body: JSON.stringify(blob(0, "not base64!")) });
    expect(plain.status).toBe(400);
    const badId = await authed(accessToken, "/v1/memory/blobs/..%2F..", { method: "PUT", body: JSON.stringify(blob(0)) });
    expect([400, 404]).toContain(badId.status);
    const big = await authed(accessToken, "/v1/memory/blobs/big", { method: "PUT", body: JSON.stringify(blob(0, "A".repeat(1_000_004))) });
    expect(big.status).toBe(413);
  });

  it("registers per-device keys and keeps users apart", async () => {
    const ada = await signIn("ka@example.com");
    const bob = await signIn("kb@example.com");
    const put = await authed(ada.accessToken, "/v1/memory/keys", { method: "PUT", body: JSON.stringify({ keyVersion: 1, publicKey: "cHVi", wrappedKey: "d3JhcA==" }) });
    expect(put.status).toBe(200);
    const { devices } = await (await authed(ada.accessToken, "/v1/devices")).json<{ devices: Array<{ id: string }> }>();
    const foreign = await authed(bob.accessToken, "/v1/memory/keys", { method: "PUT", body: JSON.stringify({ deviceId: devices[0].id, keyVersion: 1, publicKey: "cHVi" }) });
    expect(foreign.status).toBe(404);
    const keys = await (await authed(ada.accessToken, "/v1/memory/keys")).json<{ keys: Array<{ keyVersion: number; wrappedKey: string }> }>();
    expect(keys.keys).toEqual([expect.objectContaining({ keyVersion: 1, wrappedKey: "d3JhcA==" })]);
    expect((await (await authed(bob.accessToken, "/v1/memory/keys")).json<{ keys: unknown[] }>()).keys).toEqual([]);
  });
});

describe("memory keys between devices of one account (ronda 2, B8)", () => {
  it("lets a device hand the key to a waiting device, but never swap or replace another device's key", async () => {
    const mac = await signIn("two-devices@example.com", "Mac");
    const pc = await signIn("two-devices@example.com", "PC");
    const { devices } = await (await authed(mac.accessToken, "/v1/devices")).json<{ devices: Array<{ id: string; name: string }> }>();
    const pcId = devices.find((d) => d.name === "PC")?.id;
    expect(pcId).toBeTruthy();
    const put = (token: string, body: Record<string, unknown>) =>
      authed(token, "/v1/memory/keys", { method: "PUT", body: JSON.stringify({ keyVersion: 1, ...body }) });

    // The PC publishes its public key and waits; the Mac has the memory key.
    expect((await put(pc.accessToken, { publicKey: "cGNwdWI=" })).status).toBe(200);
    expect((await put(mac.accessToken, { publicKey: "bWFjcHVi", wrappedKey: "bWFjd3JhcA==" })).status).toBe(200);

    // Swapping the PC's public key for one the Mac (or an attacker on it) controls is refused.
    expect((await put(mac.accessToken, { deviceId: pcId, publicKey: "ZXZpbA==", wrappedKey: "ZXZpbHdyYXA=" })).status).toBe(403);
    // Handing over the key wrapped for the PC's own public key works, once.
    expect((await put(mac.accessToken, { deviceId: pcId, publicKey: "cGNwdWI=", wrappedKey: "Zm9ycGM=" })).status).toBe(200);
    expect((await put(mac.accessToken, { deviceId: pcId, publicKey: "cGNwdWI=", wrappedKey: "YWdhaW4=" })).status).toBe(403);
    // The PC itself can still change its own key.
    expect((await put(pc.accessToken, { publicKey: "bmV3cGM=" })).status).toBe(200);

    const keys = await (await authed(mac.accessToken, "/v1/memory/keys")).json<{
      keys: Array<{ deviceId: string; publicKey: string; wrappedKey: string | null }>;
    }>();
    expect(keys.keys.find((k) => k.deviceId === pcId)).toMatchObject({ publicKey: "bmV3cGM=", wrappedKey: null });
  });
});

describe("GDPR export and delete", () => {
  it("exports every kind of user data as JSON", async () => {
    const { accessToken } = await signIn("gdpr@example.com");
    await chat(accessToken);
    await authed(accessToken, "/v1/memory/blobs/m", { method: "PUT", body: JSON.stringify({ expectedVersion: 0, keyVersion: 1, nonce: "AAAA", ciphertext: "AAAA" }) });
    const response = await authed(accessToken, "/v1/account/export");
    expect(response.headers.get("content-disposition")).toContain("attachment");
    const data = await response.json<Record<string, unknown[]> & { user: { email: string } }>();
    expect(data.user.email).toBe("gdpr@example.com");
    for (const key of ["identities", "devices", "sessions", "webSessions", "usage", "consents", "memoryBlobs", "memoryDeviceKeys"]) {
      expect(Array.isArray(data[key])).toBe(true);
    }
    expect(data.usage).toHaveLength(1);
    expect(data.memoryBlobs).toHaveLength(1);
    expect(JSON.stringify(data)).not.toContain("refreshHash");
  });

  it("exports the account's feedback and waitlist entry, and erases the waitlist entry with the account (ronda 2, B12)", async () => {
    const email = "waiting@example.com";
    const joined = await SELF.fetch(`${base}/v1/waitlist`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ email: "Waiting@Example.com", source: "home" }) });
    expect(joined.status).toBeLessThan(300);
    const { accessToken } = await signIn(email);
    const sent = await authed(accessToken, "/v1/feedback", { method: "POST", body: JSON.stringify({ message: "Gosto muito", rating: 5 }) });
    expect(sent.status).toBeLessThan(300);

    const data = await (await authed(accessToken, "/v1/account/export")).json<{ feedback: Array<{ message: string; rating: number }>; waitlist: Array<{ email: string; source: string }> }>();
    expect(data.feedback).toMatchObject([{ message: "Gosto muito", rating: 5 }]);
    expect(data.waitlist).toMatchObject([{ email, source: "home" }]);

    expect((await authed(accessToken, "/v1/account/delete", { method: "POST", body: JSON.stringify({ confirm: email }) })).status).toBe(200);
    const again = await signIn(email);
    const fresh = await (await authed(again.accessToken, "/v1/account/export")).json<{ feedback: unknown[]; waitlist: unknown[] }>();
    expect(fresh.feedback).toEqual([]);
    expect(fresh.waitlist).toEqual([]);
  });

  it("deletes the account and everything that hangs off it", async () => {
    const { accessToken } = await signIn("bye@example.com");
    await authed(accessToken, "/v1/memory/blobs/m", { method: "PUT", body: JSON.stringify({ expectedVersion: 0, keyVersion: 1, nonce: "AAAA", ciphertext: "AAAA" }) });
    const deleted = await authed(accessToken, "/v1/account/delete", { method: "POST", body: JSON.stringify({ confirm: "bye@example.com" }) });
    expect(deleted.status).toBe(200);
    expect((await authed(accessToken, "/v1/me")).status).toBe(401);
    const again = await signIn("bye@example.com");
    const blobs = await (await authed(again.accessToken, "/v1/memory/blobs")).json<{ blobs: unknown[] }>();
    expect(blobs.blobs).toEqual([]);
  });

  it("cancels the Paddle subscription before erasing, and keeps the account if that fails", async () => {
    const env = { PADDLE_API_KEY: "k", PADDLE_API_BASE: "https://sandbox-api.paddle.com" } as unknown as Env;
    expect(await cancelSubscription(env, null)).toBe("skipped");
    expect(await cancelSubscription({} as Env, "sub_1")).toBe("skipped");
    expect(await cancelSubscription({ PADDLE_API_KEY: "k", PADDLE_API_BASE: "https://api.paddle.com" } as unknown as Env, "sub_1")).toBe("failed");
    fetchMock.get("https://sandbox-api.paddle.com").intercept({ path: "/subscriptions/sub_ok/cancel", method: "POST" }).reply(200, "{}");
    expect(await cancelSubscription(env, "sub_ok")).toBe("canceled");
    fetchMock.get("https://sandbox-api.paddle.com").intercept({ path: "/subscriptions/sub_bad/cancel", method: "POST" }).reply(500, "boom");
    expect(await cancelSubscription(env, "sub_bad")).toBe("failed");
  });

  it("uses live Paddle only when PADDLE_LIVE is 1", async () => {
    const live = { PADDLE_API_KEY: "k", PADDLE_API_BASE: "https://api.paddle.com" } as unknown as Env;
    expect(paddleAllowed(live)).toBe(false);
    expect(paddleAllowed({ ...live, PADDLE_LIVE: "0" } as Env)).toBe(false);
    expect(paddleAllowed({ ...live, PADDLE_LIVE: "1" } as Env)).toBe(true);
    expect(paddleAllowed({ PADDLE_API_BASE: "https://sandbox-api.paddle.com" } as unknown as Env)).toBe(true);
    fetchMock.get("https://api.paddle.com").intercept({ path: "/subscriptions/sub_live/cancel", method: "POST" }).reply(200, "{}");
    expect(await cancelSubscription({ ...live, PADDLE_LIVE: "1" } as Env, "sub_live")).toBe("canceled");
  });
});

describe("atomic quota and webhook dedupe", () => {
  const entry = (id: string, userId: string): UsageEntry => ({
    id, userId, requestId: id, kind: "chat", model: "m", promptTokens: 0, completionTokens: 0, costUsdMicros: 10, createdAt: new Date(),
  });

  it("never lets parallel requests overshoot the quota", async () => {
    const repo = new MemoryRepo();
    await repo.insertUser({ id: "u", email: "u@example.com", displayName: null, createdAt: new Date() });
    const limits = { dailyCostMicros: 1_000_000, weeklyCostMicros: null, monthlyCostMicros: 30, dailyRequestBackstop: 100, perMailbox: false };
    const results = await Promise.all(Array.from({ length: 10 }, (_, i) => repo.reserveUsage(entry(`e${i}`, "u"), limits, new Date())));
    expect(results.filter((r) => r === null)).toHaveLength(3);
    expect(repo.usage).toHaveLength(3);
  });

  it("counts the cost limit with the new request included", async () => {
    const repo = new MemoryRepo();
    const limits = { dailyCostMicros: 1_000_000, weeklyCostMicros: null, monthlyCostMicros: 15, dailyRequestBackstop: 100, perMailbox: false };
    expect(await repo.reserveUsage(entry("a", "u"), limits, new Date())).toBeNull();
    expect(await repo.reserveUsage(entry("b", "u"), limits, new Date())).toBe("quota_monthly");
  });

  it("claims an event once and frees the claim if applying failed", async () => {
    const repo = new MemoryRepo();
    const [a, b] = await Promise.all([repo.claimPaddleEvent("evt", "t", new Date()), repo.claimPaddleEvent("evt", "t", new Date())]);
    expect([a, b].filter(Boolean)).toHaveLength(1);
    await repo.releasePaddleEvent("evt");
    expect(await repo.claimPaddleEvent("evt", "t", new Date())).toBe(true);
    await repo.finishPaddleEvent("evt", new Date());
    await repo.releasePaddleEvent("evt");
    expect(await repo.claimPaddleEvent("evt", "t", new Date())).toBe(false);
  });

  it("answers a replayed webhook as a duplicate", async () => {
    const raw = JSON.stringify({ event_id: "evt_dup", event_type: "subscription.updated", occurred_at: new Date().toISOString(), data: { id: "sub", status: "active", customer_id: "ctm", custom_data: {} } });
    const signature = await signPaddle(raw, "test-webhook-secret", Math.floor(Date.now() / 1000));
    const send = () => SELF.fetch(`${base}/v1/paddle/webhook`, { method: "POST", headers: { "content-type": "application/json", "paddle-signature": signature }, body: raw });
    const [one, two] = await Promise.all([send(), send()]);
    const bodies = [await one.json<{ duplicate?: boolean }>(), await two.json<{ duplicate?: boolean }>()];
    expect(bodies.filter((b) => b.duplicate)).toHaveLength(1);
  });
});

describe("base64 guard", () => {
  it("accepts base64 and rejects everything else", () => {
    expect(isBase64("AAAA", 10)).toBe(true);
    expect(isBase64("AAA", 10)).toBe(false);
    expect(isBase64("hello world!", 100)).toBe(false);
    expect(isBase64("AAAAAAAA", 4)).toBe(false);
  });
});
