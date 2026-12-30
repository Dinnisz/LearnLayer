import { readFileSync } from "node:fs";
import { PGlite } from "@electric-sql/pglite";
import { PGLiteSocketServer } from "@electric-sql/pglite-socket";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { createPostgresRepo } from "../src/db/postgres";
import type { Repo } from "../src/types";

// Below 32768: Linux hands out ports above it to other connections, and one of those can already hold ours.
const PORT = 20000 + Math.floor(Math.random() * 10000);
let db: PGlite;
let server: PGLiteSocketServer;
let repo: Repo;
let pools: Repo[] | null = null;

/** Three pools of five connections, made once: the socket server allows 20 in all. */
function racePools(): Repo[] {
  pools ??= [repo, ...Array.from({ length: 2 }, () => createPostgresRepo(`postgres://postgres@127.0.0.1:${PORT}/postgres`))];
  return pools;
}

const userId = "00000000-0000-4000-8000-000000000001";
const deviceId = "00000000-0000-4000-8000-0000000000d1";
const otherDevice = "00000000-0000-4000-8000-0000000000d2";
const now = new Date("2026-10-27T12:00:00Z");

beforeAll(async () => {
  db = new PGlite();
  for (const f of ["0001_init.sql", "0002_accounts.sql", "0003_prod_readiness.sql", "0004_admin.sql", "0005_usage_context.sql", "0006_growth.sql", "0007_promo_codes.sql", "0008_deleted_usage.sql", "0009_promo_signups.sql", "0010_explanation_reports.sql"]) {
    await db.exec(readFileSync(new URL(`../migrations/${f}`, import.meta.url), "utf8"));
  }
  server = new PGLiteSocketServer({ db, port: PORT, maxConnections: 20 });
  await server.start();
  repo = createPostgresRepo(`postgres://postgres@127.0.0.1:${PORT}/postgres`);
  await repo.insertUser({ id: userId, email: "a.b+x@gmail.com", displayName: null, createdAt: now });
  for (const id of [deviceId, otherDevice]) {
    await repo.insertDevice({ id, userId, name: id === deviceId ? "Mac" : "iPad", createdAt: now, lastSeenAt: now });
  }
  await repo.insertSession({
    id: "00000000-0000-4000-8000-0000000000e1", userId, deviceId: otherDevice, refreshHash: "h1",
    expiresAt: new Date(now.getTime() + 86400000), revokedAt: null, createdAt: now,
  });
});

afterAll(async () => {
  await server?.stop();
  await db?.close();
});

describe("postgres repo on real Postgres", () => {
  it("pings and lists devices", async () => {
    await repo.ping();
    expect((await repo.listDevices(userId)).map((d) => d.name).sort()).toEqual(["Mac", "iPad"]);
  });

  it("revokes a device and its sessions", async () => {
    expect(await repo.revokeDevice(userId, otherDevice, now)).toBe(true);
    expect(await repo.isDeviceActive(otherDevice)).toBe(false);
    expect(await repo.isDeviceActive(deviceId)).toBe(true);
    expect((await repo.findSessionByHash("h1"))?.revokedAt).not.toBeNull();
  });

  it("reserves usage atomically and totals it in SQL", async () => {
    const limits = { dailyCostMicros: 200, weeklyCostMicros: null, monthlyCostMicros: 1_000_000, dailyRequestBackstop: 100, perMailbox: true };
    const entry = (n: number) => ({
      id: `00000000-0000-4000-8000-00000000010${n}`, userId, requestId: `r${n}`, kind: "chat" as const,
      model: "m", promptTokens: 1, completionTokens: 1, costUsdMicros: 100, createdAt: now,
    });
    // PGlite is one session, so these run one after another; the lock itself is Postgres's.
    const results: (string | null)[] = [];
    for (const n of [1, 2, 3]) results.push(await repo.reserveUsage(entry(n), limits, now));
    expect(results.filter((r) => r === null)).toHaveLength(2);
    expect(results).toContain("quota_daily");
    const totals = await repo.usageTotals(userId, now);
    expect(totals.dailyRequests).toBe(2);
    expect(totals.monthlyCostMicros).toBe(200);
  });

  it("dedupes webhooks claim-first", async () => {
    expect(await repo.claimPaddleEvent("evt_1", "t", now)).toBe(true);
    expect(await repo.claimPaddleEvent("evt_1", "t", now)).toBe(false);
    await repo.finishPaddleEvent("evt_1", now);
    expect(await repo.claimPaddleEvent("evt_2", "t", now)).toBe(true);
    await repo.releasePaddleEvent("evt_2");
    expect(await repo.claimPaddleEvent("evt_2", "t", now)).toBe(true);
  });

  it("stores consents once per version", async () => {
    const c = { id: "00000000-0000-4000-8000-0000000000c1", userId, document: "terms" as const, version: "2026-10", acceptedAt: now };
    await repo.recordConsent(c);
    await repo.recordConsent({ ...c, id: "00000000-0000-4000-8000-0000000000c2" });
    expect((await repo.listConsents(userId)).map((x) => x.version)).toEqual(["2026-10"]);
  });

  it("syncs memory blobs with optimistic versions", async () => {
    await repo.putDeviceKey({ deviceId, userId, keyVersion: 1, publicKey: "cGs=", wrappedKey: null, createdAt: now });
    expect(await repo.listDeviceKeys(userId)).toHaveLength(1);
    const blob = { userId, blobId: "memoria", version: 0, keyVersion: 1, nonce: "bm9uY2U=", ciphertext: "Y3Q=", deviceId, updatedAt: now };
    expect(await repo.putMemoryBlob(blob, 0)).toEqual({ ok: true, version: 1 });
    expect(await repo.putMemoryBlob(blob, 0)).toEqual({ ok: false, currentVersion: 1 });
    const later = new Date(now.getTime() + 1000);
    expect(await repo.putMemoryBlob({ ...blob, ciphertext: "Y3Qy", updatedAt: later }, 1)).toEqual({ ok: true, version: 2 });
    expect(await repo.putMemoryBlob(blob, 1)).toEqual({ ok: false, currentVersion: 2 });
    expect(await repo.listMemoryBlobs(userId, now)).toHaveLength(1);
    expect(await repo.listMemoryBlobs(userId, later)).toHaveLength(0);
  });

  it("answers the admin panel's grouped reads in SQL", async () => {
    const other = "00000000-0000-4000-8000-000000000002";
    await repo.insertUser({ id: other, email: "under_score@example.com", displayName: null, createdAt: now });
    await repo.insertUsage({ id: "00000000-0000-4000-8000-000000000201", userId: other, requestId: "a1", kind: "speech", model: "s", promptTokens: 0, completionTokens: 0, costUsdMicros: 7, createdAt: now });
    await repo.insertUsage({ id: "00000000-0000-4000-8000-000000000202", userId: other, requestId: "a2", kind: "speech", model: "s", promptTokens: 0, completionTokens: 0, costUsdMicros: 3, createdAt: now });
    expect(await repo.adminCountUsers()).toBe(2);
    expect(await repo.adminSignupsSince(new Date("2026-10-01T00:00:00Z"))).toEqual([{ day: "2026-10-27", count: 2 }]);
    const rows = await repo.adminUsageSince(new Date("2026-10-27T00:00:00Z"));
    expect(rows.find((r) => r.userId === other)).toEqual({ day: "2026-10-27", userId: other, kind: "speech", model: "s", requests: 2, costUsdMicros: 10 });
    // "_" is literal, not a LIKE wildcard; matching ignores case.
    expect((await repo.adminSearchUsers("UNDER_", 10)).map((u) => u.id)).toEqual([other]);
    expect(await repo.adminSearchUsers("under%", 10)).toEqual([]);
    expect((await repo.adminSearchUsers(other, 10)).map((u) => u.id)).toEqual([other]);
    expect((await repo.adminUsersByIds([other])).map((u) => u.email)).toEqual(["under_score@example.com"]);
    expect((await repo.adminRecentUsage(other, 1))[0]).toMatchObject({ kind: "speech", costUsdMicros: expect.any(Number) });
    expect(await repo.adminListSubscriptions()).toEqual([]);
    await repo.deleteAccount(other);
  });

  it("keeps an audit trail and resets a user's quota without touching the ledger", async () => {
    const other = "00000000-0000-4000-8000-000000000003";
    await repo.insertUser({ id: other, email: "reset@example.com", displayName: null, createdAt: now });
    const limits = { dailyCostMicros: 150, weeklyCostMicros: null, monthlyCostMicros: 1_000_000, dailyRequestBackstop: 100, perMailbox: false };
    const entry = (n: number, at: Date) => ({
      id: `00000000-0000-4000-8000-00000000030${n}`, userId: other, requestId: `q${n}`, kind: "chat" as const,
      model: "m", promptTokens: 0, completionTokens: 0, costUsdMicros: 100, createdAt: at,
    });
    expect(await repo.reserveUsage(entry(1, now), limits, now)).toBeNull();
    expect(await repo.reserveUsage(entry(2, now), limits, now)).toBe("quota_daily");
    const later = new Date(now.getTime() + 1000);
    await repo.setQuotaReset(other, later);
    await repo.setQuotaReset(other, later); // upsert
    expect((await repo.usageTotals(other, later)).dailyCostMicros).toBe(0);
    expect(await repo.reserveUsage(entry(3, later), limits, later)).toBeNull();
    expect(await repo.adminCostSince(new Date("2026-10-27T00:00:00Z"))).toBeGreaterThanOrEqual(200);

    await repo.adminRecordAction({ id: "00000000-0000-4000-8000-000000000401", adminUserId: userId, targetUserId: other, action: "reset_quota", detail: { a: 1 }, createdAt: now });
    await repo.adminRecordAction({ id: "00000000-0000-4000-8000-000000000402", adminUserId: userId, targetUserId: null, action: "other", detail: {}, createdAt: later });
    expect((await repo.adminListActions(other, 10)).map((a) => [a.action, a.detail])).toEqual([["reset_quota", { a: 1 }]]);
    expect((await repo.adminListActions(null, 10)).map((a) => a.action)).toEqual(["other", "reset_quota"]);
    await repo.deleteAccount(other);
    // The audit row outlives the account; the reset goes with it.
    expect(await repo.adminListActions(other, 10)).toHaveLength(1);
    const resets = await db.query<{ n: number }>("select count(*)::int n from quota_resets");
    expect(resets.rows[0].n).toBe(0);
  });

  it("groups usage by subject and step, and counts model errors", async () => {
    await repo.insertUsage({
      id: "00000000-0000-4000-8000-000000000501", userId, requestId: "ctx1", kind: "chat", model: "m",
      promptTokens: 10, completionTokens: 1, costUsdMicros: 5, createdAt: now, area: "math", step: "hint", route: "fast", continuation: true, cachedTokens: 0,
    });
    await repo.updateUsage("00000000-0000-4000-8000-000000000501", { promptTokens: 10, completionTokens: 1, costUsdMicros: 5, cachedTokens: 7 });
    const rows = await repo.adminUsageBreakdown(new Date("2026-10-27T00:00:00Z"));
    expect(rows.find((r) => r.area === "math")).toEqual({ area: "math", step: "hint", route: "fast", kind: "chat", requests: 1, costUsdMicros: 5, promptTokens: 10, cachedTokens: 7 });
    await repo.recordModelError({ id: "00000000-0000-4000-8000-000000000601", userId, kind: "chat", model: "m", status: 429, createdAt: now });
    await repo.recordModelError({ id: "00000000-0000-4000-8000-000000000602", userId: null, kind: "chat", model: "m", status: 429, createdAt: now });
    expect(await repo.adminErrorsSince(new Date("2026-10-27T00:00:00Z"))).toEqual([{ day: "2026-10-27", model: "m", status: 429, count: 2 }]);
  });

  it("stores the waitlist once per email and feedback with its author", async () => {
    const entry = { id: "00000000-0000-4000-8000-000000000701", email: "w@example.com", source: "site", locale: "pt", createdAt: now };
    expect(await repo.addToWaitlist(entry)).toBe("added");
    expect(await repo.addToWaitlist({ ...entry, id: "00000000-0000-4000-8000-000000000702" })).toBe("exists");
    const list = await repo.adminWaitlist(new Date("2026-10-01T00:00:00Z"), 10);
    expect(list).toMatchObject({ total: 1, byDay: [{ day: "2026-10-27", count: 1 }], latest: [{ email: "w@example.com", source: "site" }] });
    await repo.insertFeedback({ id: "00000000-0000-4000-8000-000000000801", userId, message: "ok", rating: 4, context: null, createdAt: now });
    expect((await repo.adminListFeedback(5))[0]).toMatchObject({ message: "ok", rating: 4, email: "a.b+x@gmail.com" });
  });

  it("keeps reported explanations until they are resolved", async () => {
    const report = {
      id: "00000000-0000-4000-8000-000000000901", userId, kind: "wrong_answer" as const, details: "O sinal está trocado",
      question: "Calcula 2 − 5.", solution: "3", subject: "Matemática", version: "0.1.4", platform: "windows", createdAt: now, resolvedAt: null,
    };
    await repo.insertReport(report);
    expect(await repo.adminListReports(false, 10)).toEqual({ open: 1, reports: [{ ...report, email: "a.b+x@gmail.com" }] });
    expect(await repo.adminResolveReport(report.id, now)).toBe(true);
    expect(await repo.adminListReports(false, 10)).toEqual({ open: 0, reports: [] });
    expect((await repo.adminListReports(true, 10)).reports[0]?.resolvedAt).toEqual(now);
    expect(await repo.adminResolveReport(report.id, null)).toBe(true);
    expect((await repo.adminListReports(false, 10)).open).toBe(1);
    expect(await repo.adminResolveReport("00000000-0000-4000-8000-000000000999", now)).toBe(false);
  });

  it("keeps influencer codes and their payments, once per transaction", async () => {
    await repo.createPromoCode({ code: "ANA20", label: "Ana", percent: 20, months: 3, paddleDiscountId: "dsc_1", active: true, createdAt: now });
    expect(await repo.createPromoCode({ code: "ANA20", label: "x", percent: 5, months: null, paddleDiscountId: null, active: true, createdAt: now })).toBe("exists");
    expect(await repo.findPromoCodeByDiscount("dsc_1")).toMatchObject({ code: "ANA20", months: 3, active: true });
    const pay = { transactionId: "txn_1", code: "ANA20", userId, totalCents: 799, currency: "EUR", createdAt: now };
    await repo.recordPromoPayment(pay);
    await repo.recordPromoPayment(pay);
    await repo.recordPromoPayment({ ...pay, transactionId: "txn_2", currency: "USD", totalCents: 899 });
    await repo.countPromoSignup("ANA20", now);
    await repo.countPromoSignup("ANA20", now);
    await repo.countPromoSignup("ANA20", new Date(now.getTime() + 86400000));
    await repo.countPromoSignup("NOPE99", now);
    await repo.setPromoCodeActive("ANA20", false);
    await repo.countPromoSignup("ANA20", now);
    expect(await repo.adminPromoStats()).toMatchObject([
      { code: "ANA20", active: false, signups: 3, customers: 1, payments: 2, revenue: [{ currency: "EUR", cents: 799 }, { currency: "USD", cents: 899 }] },
    ]);
  });

  it("still lists codes on a database without the signups table", async () => {
    await db.exec("alter table promo_signups rename to promo_signups_away");
    expect((await repo.adminPromoStats())[0]).toMatchObject({ code: "ANA20", signups: null, customers: 1 });
    await expect(repo.countPromoSignup("ANA20", now)).rejects.toThrow();
    await db.exec("alter table promo_signups_away rename to promo_signups");
  });

  it("keeps an erased account's month against its mailbox, without the user (ronda 2, M1)", async () => {
    const at = new Date();
    const limits = { dailyCostMicros: 10_000, weeklyCostMicros: null, monthlyCostMicros: 1_000, dailyRequestBackstop: 100, perMailbox: true };
    const spend = (id: string, user: string, cost: number) => ({
      id, userId: user, requestId: id, kind: "chat" as const, model: "m", promptTokens: 1, completionTokens: 1, costUsdMicros: cost, createdAt: at,
    });
    const first = "00000000-0000-4000-8000-0000000002a1";
    await repo.insertUser({ id: first, email: "erase.me@gmail.com", displayName: null, createdAt: at });
    expect(await repo.reserveUsage(spend("00000000-0000-4000-8000-0000000002b1", first, 900), limits, at)).toBeNull();
    await repo.deleteAccount(first);
    const kept = await db.query<{ n: number; hash: string }>("select count(*)::int n, min(mailbox_hash) hash from deleted_usage");
    expect(kept.rows[0].n).toBe(1);
    expect(kept.rows[0].hash).not.toContain("erase");

    // Same mailbox again (dots and a +tag): the month continues, it does not start over.
    const second = "00000000-0000-4000-8000-0000000002a2";
    await repo.insertUser({ id: second, email: "eraseme+again@gmail.com", displayName: null, createdAt: at });
    expect(await repo.reserveUsage(spend("00000000-0000-4000-8000-0000000002b2", second, 200), limits, at)).toBe("quota_monthly");
    expect(await repo.reserveUsage(spend("00000000-0000-4000-8000-0000000002b3", second, 100), limits, at)).toBeNull();
    // A paid account is counted per user, so the erased mailbox's spend does not touch it.
    expect(await repo.reserveUsage(spend("00000000-0000-4000-8000-0000000002b4", second, 800), { ...limits, perMailbox: false }, at)).toBeNull();
    // A different mailbox starts its own month.
    const other = "00000000-0000-4000-8000-0000000002a3";
    await repo.insertUser({ id: other, email: "someone.else@example.com", displayName: null, createdAt: at });
    expect(await repo.reserveUsage(spend("00000000-0000-4000-8000-0000000002b5", other, 900), limits, at)).toBeNull();
  });

  it("ends every open site session of one account (ronda 2, B13)", async () => {
    const session = (id: string, revokedAt: Date | null) => ({
      id, userId, secretHash: `hash-${id}`, csrfToken: `csrf-${id}`, expiresAt: new Date(now.getTime() + 86400000), revokedAt, createdAt: now,
    });
    await repo.insertWebSession(session("00000000-0000-4000-8000-0000000004a1", null));
    await repo.insertWebSession(session("00000000-0000-4000-8000-0000000004a2", null));
    await repo.insertWebSession(session("00000000-0000-4000-8000-0000000004a3", now));
    expect(await repo.revokeAllWebSessions(userId, now)).toBe(2);
    expect(await repo.revokeAllWebSessions(userId, now)).toBe(0);
    expect((await repo.findWebSessionByHash("hash-00000000-0000-4000-8000-0000000004a1"))?.revokedAt).not.toBeNull();
  });

  // Ronda 2, M2 and B1: each request is its own connection here, as Worker isolates are. Reading the attempts and
  // then writing them let 12 to 14 of 20 parallel guesses through a limit of 5 on Postgres 17; one refresh token gave
  // 2 to 4 sessions.
  it("spends at most the allowed attempts on a code, however many guesses race", async () => {
    // Twenty guesses over three pools of five connections (the socket server allows 20 in all).
    const pools = racePools();
    const racers = Array.from({ length: 20 }, (_, i) => pools[i % pools.length]);
    const id = "00000000-0000-4000-8000-0000000000c9";
    await repo.insertCode({ id, email: "race@example.com", codeHash: "h", expiresAt: new Date(Date.now() + 600_000), attempts: 0, consumedAt: null, createdAt: new Date() });
    const taken = await Promise.all(racers.map((r) => r.takeCodeAttempt(id, 5)));
    expect(taken.filter(Boolean)).toHaveLength(5);
    const consumed = await Promise.all(racers.slice(0, 5).map((r) => r.consumeCodeOnce(id, new Date())));
    expect(consumed.filter(Boolean)).toHaveLength(1);
  });

  it("lets one of many racing refreshes revoke a session", async () => {
    const pools = racePools();
    const racers = Array.from({ length: 10 }, (_, i) => pools[i % pools.length]);
    const sessionId = "00000000-0000-4000-8000-0000000000e9";
    await repo.insertSession({
      id: sessionId, userId, deviceId, refreshHash: "race-hash",
      expiresAt: new Date(Date.now() + 86_400_000), revokedAt: null, createdAt: new Date(),
    });
    const won = await Promise.all(racers.map((r) => r.revokeSessionOnce(sessionId, new Date())));
    expect(won.filter(Boolean)).toHaveLength(1);
  });

  it("exports everything, then deletes the account with cascades", async () => {
    await repo.addToWaitlist({ id: "00000000-0000-4000-8000-0000000003a1", email: "A.B+x@gmail.com", source: "home", locale: "pt", createdAt: now });
    await repo.insertFeedback({ id: "00000000-0000-4000-8000-0000000003b1", userId, message: "Mine", rating: 4, context: null, createdAt: now });
    const exported = await repo.exportUser(userId);
    expect(exported?.waitlist).toMatchObject([{ email: "A.B+x@gmail.com", source: "home", locale: "pt" }]);
    expect(exported?.feedback).toEqual(expect.arrayContaining([expect.objectContaining({ message: "Mine", rating: 4 })]));
    expect(exported?.devices).toHaveLength(2);
    expect(exported?.memoryBlobs).toHaveLength(1);
    expect(exported?.consents).toHaveLength(1);
    expect(exported?.reports).toMatchObject([{ kind: "wrong_answer", question: "Calcula 2 − 5." }]);
    await repo.deleteAccount(userId);
    expect(await repo.findUserById(userId)).toBeNull();
    expect((await repo.adminListReports(false, 10)).open).toBe(0);
    // Ronda 2, B12: the waitlist entry with the same address goes too (it has no user id to cascade from).
    const waiting = await db.query<{ n: number }>("select count(*)::int n from waitlist where lower(email) = 'a.b+x@gmail.com'");
    expect(waiting.rows[0].n).toBe(0);
    const left = await db.query<{ n: number }>("select count(*)::int n from memory_blobs");
    expect(left.rows[0].n).toBe(0);
    expect((await repo.adminPromoStats())[0]).toMatchObject({ payments: 2 });
  });
});
