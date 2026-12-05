import type { Context, Hono } from "hono";
import { iso, randomId } from "./crypto";
import { log } from "./log";
import type { ConsentDocument, Env, Repo, User } from "./types";

type Ctx = Context<{ Bindings: Env }>;
type Opened = { repo: Repo; user: User; userId: string; deviceId: string | null };

interface Helpers {
  openAccount: (c: Ctx) => Promise<Opened | Response>;
  fail: (c: Ctx, status: number, code: string, message: string) => Response;
  readJson: (c: Ctx) => Promise<Record<string, unknown>>;
}

export const MAX_BLOB_BYTES = 1_000_000;
const BLOB_ID = /^[A-Za-z0-9_.-]{1,64}$/;
const BASE64 = /^[A-Za-z0-9+/]*={0,2}$/;

export function isBase64(value: unknown, maxLength: number): value is string {
  return typeof value === "string" && value.length > 0 && value.length <= maxLength && value.length % 4 === 0 && BASE64.test(value);
}

export function currentVersions(env: Env): Record<ConsentDocument, string> {
  return { terms: env.TERMS_VERSION || "2026-11", privacy: env.PRIVACY_VERSION || "2026-11" };
}

/** Devices, consents, GDPR export and encrypted Memória sync. */
export function registerProdRoutes(app: Hono<{ Bindings: Env }>, h: Helpers): void {
  app.get("/v1/devices", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const devices = await opened.repo.listDevices(opened.userId);
    return c.json({
      devices: devices.map((d) => ({
        id: d.id,
        name: d.name,
        createdAt: iso(d.createdAt),
        lastSeenAt: iso(d.lastSeenAt),
        revoked: !!d.revokedAt,
        current: d.id === opened.deviceId,
      })),
    });
  });

  app.post("/v1/devices/:id/revoke", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const ok = await opened.repo.revokeDevice(opened.userId, c.req.param("id"), new Date());
    if (!ok) return h.fail(c, 404, "not_found", "That device isn’t on your account.");
    log("device.revoked", { userId: opened.userId });
    return c.json({ ok: true });
  });

  // "Sign out everywhere" (ronda 2, B13): every computer and every browser of the account, this one included. A stolen
  // site cookie otherwise lived its full 30 days with no way to end it.
  app.post("/v1/account/sessions/revoke-all", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const now = new Date();
    let devices = 0;
    for (const device of await opened.repo.listDevices(opened.userId)) {
      if (!device.revokedAt && (await opened.repo.revokeDevice(opened.userId, device.id, now))) devices += 1;
    }
    const webSessions = await opened.repo.revokeAllWebSessions(opened.userId, now);
    log("account.signed_out_everywhere", { userId: opened.userId, devices, webSessions });
    return c.json({ ok: true, devices, webSessions });
  });

  app.get("/v1/account/consents", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const versions = currentVersions(c.env);
    const consents = await opened.repo.listConsents(opened.userId);
    const has = (doc: ConsentDocument) => consents.some((x) => x.document === doc && x.version === versions[doc]);
    return c.json({
      current: versions,
      upToDate: has("terms") && has("privacy"),
      consents: consents.map((x) => ({ document: x.document, version: x.version, acceptedAt: iso(x.acceptedAt) })),
    });
  });

  app.post("/v1/account/consents", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const body = await h.readJson(c);
    const versions = currentVersions(c.env);
    const now = new Date();
    let recorded = 0;
    for (const doc of ["terms", "privacy"] as const) {
      const version = body[doc];
      if (version === undefined) continue;
      // Only the version currently published can be accepted.
      if (version !== versions[doc]) return h.fail(c, 409, "stale_version", "The terms changed. Reload and accept the current version.");
      await opened.repo.recordConsent({ id: randomId(), userId: opened.userId, document: doc, version, acceptedAt: now });
      recorded += 1;
    }
    if (!recorded) return h.fail(c, 400, "bad_request", "Nothing to accept.");
    log("consent.recorded", { userId: opened.userId, count: recorded });
    return c.json({ ok: true });
  });

  app.get("/v1/account/export", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const data = await opened.repo.exportUser(opened.userId);
    if (!data) return h.fail(c, 404, "not_found", "Account not found.");
    log("account.exported", { userId: opened.userId });
    return new Response(JSON.stringify({ exportedAt: iso(new Date()), format: "learnlayer-export-v1", ...data }, null, 2), {
      headers: {
        "content-type": "application/json; charset=utf-8",
        "content-disposition": 'attachment; filename="learnlayer-export.json"',
        "cache-control": "no-store",
      },
    });
  });

  // --- Encrypted Memória sync. The server stores ciphertext only. ---

  app.get("/v1/memory/keys", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const keys = await opened.repo.listDeviceKeys(opened.userId);
    return c.json({
      keys: keys.map((k) => ({ deviceId: k.deviceId, keyVersion: k.keyVersion, publicKey: k.publicKey, wrappedKey: k.wrappedKey })),
    });
  });

  app.put("/v1/memory/keys", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const body = await h.readJson(c);
    const deviceId = typeof body.deviceId === "string" ? body.deviceId : opened.deviceId;
    const keyVersion = body.keyVersion;
    if (!deviceId || !Number.isInteger(keyVersion) || (keyVersion as number) < 1) return h.fail(c, 400, "bad_request", "Missing device or key version.");
    if (!isBase64(body.publicKey, 4096)) return h.fail(c, 400, "bad_request", "The public key must be base64.");
    if (body.wrappedKey != null && !isBase64(body.wrappedKey, 4096)) return h.fail(c, 400, "bad_request", "The wrapped key must be base64.");
    const devices = await opened.repo.listDevices(opened.userId);
    const device = devices.find((d) => d.id === deviceId);
    if (!device || device.revokedAt) return h.fail(c, 404, "not_found", "That device isn’t on your account.");
    // Another device of the account may only hand a waiting device the memory key, wrapped for the public key that
    // device published itself; it can never swap that public key or replace a key it already has (ronda 2, B8).
    if (deviceId !== opened.deviceId) {
      const current = (await opened.repo.listDeviceKeys(opened.userId)).find((k) => k.deviceId === deviceId);
      if (!current || current.wrappedKey != null || current.publicKey !== body.publicKey || body.wrappedKey == null) {
        return h.fail(c, 403, "forbidden", "Only that device can change its own key.");
      }
    }
    await opened.repo.putDeviceKey({
      deviceId,
      userId: opened.userId,
      keyVersion: keyVersion as number,
      publicKey: body.publicKey as string,
      wrappedKey: (body.wrappedKey as string | undefined) ?? null,
      createdAt: new Date(),
    });
    return c.json({ ok: true });
  });

  app.get("/v1/memory/blobs", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const sinceRaw = c.req.query("since");
    const since = sinceRaw ? new Date(sinceRaw) : null;
    if (since && Number.isNaN(since.getTime())) return h.fail(c, 400, "bad_request", "Bad since timestamp.");
    const blobs = await opened.repo.listMemoryBlobs(opened.userId, since);
    return c.json({
      blobs: blobs.map((b) => ({
        id: b.blobId,
        version: b.version,
        keyVersion: b.keyVersion,
        nonce: b.nonce,
        ciphertext: b.ciphertext,
        updatedAt: iso(b.updatedAt),
      })),
    });
  });

  app.put("/v1/memory/blobs/:id", async (c) => {
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened;
    const blobId = c.req.param("id");
    if (!BLOB_ID.test(blobId)) return h.fail(c, 400, "bad_request", "Bad blob id.");
    const body = await h.readJson(c);
    const expected = body.expectedVersion;
    const keyVersion = body.keyVersion;
    if (!Number.isInteger(expected) || (expected as number) < 0) return h.fail(c, 400, "bad_request", "expectedVersion is required.");
    if (!Number.isInteger(keyVersion) || (keyVersion as number) < 1) return h.fail(c, 400, "bad_request", "keyVersion is required.");
    if (!isBase64(body.nonce, 64)) return h.fail(c, 400, "bad_request", "The nonce must be base64.");
    if (!isBase64(body.ciphertext, MAX_BLOB_BYTES)) {
      return typeof body.ciphertext === "string" && body.ciphertext.length > MAX_BLOB_BYTES
        ? h.fail(c, 413, "too_large", "That memory is too large to sync.")
        : h.fail(c, 400, "bad_request", "The ciphertext must be base64.");
    }
    const result = await opened.repo.putMemoryBlob(
      {
        userId: opened.userId,
        blobId,
        version: 0,
        keyVersion: keyVersion as number,
        nonce: body.nonce as string,
        ciphertext: body.ciphertext as string,
        deviceId: opened.deviceId,
        updatedAt: new Date(),
      },
      expected as number,
    );
    if (!result.ok) return c.json({ error: { code: "version_conflict", message: "Another device changed this. Pull and retry." }, currentVersion: result.currentVersion }, 409);
    return c.json({ ok: true, version: result.version });
  });
}
