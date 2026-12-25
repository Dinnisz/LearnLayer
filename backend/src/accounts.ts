import { iso, randomId, randomToken, safeEqual, sha256Hex, signAccessToken } from "./crypto";
import { cleanName } from "./oidc";
import { pkceChallenge, validChallenge, validVerifier } from "./pkce";
import type { Env, IdentityProvider, Repo, User } from "./types";

export interface TokenBody {
  accessToken: string;
  refreshToken: string;
  accessExpiresAt: string;
  user: { id: string; email: string; name: string | null };
}

export interface Handoff {
  codeChallenge: string | null;
  appState: string | null;
  redirectUri: string | null;
}

export function appRedirectUri(env: Env): string {
  const configured = env.APP_REDIRECT_URI?.trim();
  return configured || "learnlayer://auth/callback";
}

export function readHandoff(
  input: { codeChallenge?: unknown; appState?: unknown; redirectUri?: unknown },
  env: Env,
): Handoff | null {
  const challenge = typeof input.codeChallenge === "string" ? input.codeChallenge : "";
  const appState = typeof input.appState === "string" ? input.appState : "";
  const redirect = typeof input.redirectUri === "string" ? input.redirectUri : "";
  if (!challenge && !appState && !redirect) return { codeChallenge: null, appState: null, redirectUri: null };
  if (!validChallenge(challenge)) return null;
  if (!/^[A-Za-z0-9._~-]{16,200}$/.test(appState)) return null;
  if (redirect !== appRedirectUri(env)) return null;
  return { codeChallenge: challenge, appState, redirectUri: redirect };
}

/**
 * A path on this same site to open after signing in, or null (ronda 2, N1). Browsers drop tabs and line breaks inside
 * a URL and read a backslash as a slash, so "/<tab>/evil.example" or "/<backslash>evil.example" would leave the site:
 * any control character or backslash is refused, and what is left must resolve to the same origin. Keep in step with
 * landing/src/scripts/next-path.ts.
 */
export function safeNextPath(value: unknown): string | null {
  if (typeof value !== "string" || value.length === 0 || value.length > 200) return null;
  if (!value.startsWith("/") || /[\u0000-\u001f\u007f\\]/.test(value)) return null;
  const base = "https://next.invalid";
  try {
    return new URL(value, base).origin === base ? value : null;
  } catch {
    return null;
  }
}

export function safeNext(value: unknown): string {
  return safeNextPath(value) ?? "/account";
}

export function loginPath(lang: unknown): string {
  return lang === "en" ? "/en/login" : "/login";
}

export async function linkSignIn(
  repo: Repo,
  input: {
    provider: IdentityProvider;
    subject: string;
    email: string | null;
    emailVerified: boolean;
    name: string | null;
    now: Date;
  },
): Promise<{ ok: true; user: User; created: boolean } | { ok: false; code: "need_email" | "unverified" | "bad_token" }> {
  const subject = input.subject.trim();
  if (!subject || subject.length > 255) return { ok: false, code: "bad_token" };
  const existing = await repo.findIdentity(input.provider, subject);
  if (existing) {
    const user = await repo.findUserById(existing.userId);
    if (!user) return { ok: false, code: "bad_token" };
    if (input.name) await repo.setDisplayNameIfEmpty(user.id, input.name);
    return { ok: true, user: (await repo.findUserById(user.id)) ?? user, created: false };
  }
  if (!input.emailVerified) return { ok: false, code: "unverified" };
  if (!input.email) return { ok: false, code: "need_email" };
  let user = await repo.findUserByEmail(input.email);
  const created = !user;
  if (!user) {
    user = { id: randomId(), email: input.email, displayName: input.name, createdAt: input.now };
    await repo.insertUser(user);
  } else if (input.name) {
    await repo.setDisplayNameIfEmpty(user.id, input.name);
    user = (await repo.findUserById(user.id)) ?? user;
  }
  const inserted = await repo.insertIdentity({
    id: randomId(),
    userId: user.id,
    provider: input.provider,
    subject,
    email: input.email,
    createdAt: input.now,
  });
  if (inserted === "exists") {
    const winner = await repo.findIdentity(input.provider, subject);
    const owner = winner ? await repo.findUserById(winner.userId) : null;
    if (!owner) return { ok: false, code: "bad_token" };
    return { ok: true, user: owner, created: false };
  }
  return { ok: true, user, created };
}

export async function issueSession(
  repo: Repo,
  user: User,
  deviceName: string,
  secret: string,
  accessTtl: number,
  refreshTtl: number,
  now: Date,
): Promise<TokenBody> {
  const deviceId = randomId();
  const name = deviceName.trim().slice(0, 80) || "Mac";
  await repo.insertDevice({ id: deviceId, userId: user.id, name, createdAt: now, lastSeenAt: now });
  const refreshToken = randomToken();
  const access = await signAccessToken({ sub: user.id, did: deviceId }, secret, accessTtl, Math.floor(now.getTime() / 1000));
  await repo.insertSession({
    id: randomId(),
    userId: user.id,
    deviceId,
    refreshHash: await sha256Hex(`${secret}:refresh:${refreshToken}`),
    expiresAt: new Date(now.getTime() + refreshTtl * 1000),
    revokedAt: null,
    createdAt: now,
  });
  return {
    accessToken: access.token,
    refreshToken,
    accessExpiresAt: iso(new Date(access.exp * 1000)),
    user: { id: user.id, email: user.email, name: user.displayName },
  };
}

export async function createWebSession(repo: Repo, userId: string, secret: string, now: Date): Promise<{ secret: string; csrf: string }> {
  const sessionSecret = randomToken();
  const csrf = randomToken();
  await repo.insertWebSession({
    id: randomId(),
    userId,
    secretHash: await sha256Hex(`${secret}:web:${sessionSecret}`),
    csrfToken: csrf,
    expiresAt: new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000),
    revokedAt: null,
    createdAt: now,
  });
  return { secret: sessionSecret, csrf };
}

export async function appRedirectFor(repo: Repo, user: User, handoff: Handoff, secret: string, now: Date): Promise<string | null> {
  if (!handoff.codeChallenge || !handoff.appState || !handoff.redirectUri) return null;
  const code = randomToken(32);
  await repo.insertAppCode({
    codeHash: await sha256Hex(`${secret}:app:${code}`),
    userId: user.id,
    codeChallenge: handoff.codeChallenge,
    redirectUri: handoff.redirectUri,
    expiresAt: new Date(now.getTime() + 2 * 60 * 1000),
    consumedAt: null,
  });
  const url = new URL(handoff.redirectUri);
  url.searchParams.set("code", code);
  url.searchParams.set("state", handoff.appState);
  return url.toString();
}

export async function exchangeAppCode(
  repo: Repo,
  secret: string,
  code: string,
  verifier: string,
  deviceName: string,
  accessTtl: number,
  refreshTtl: number,
  now: Date,
): Promise<{ ok: true; tokens: TokenBody } | { ok: false; status: number; code: string; message: string }> {
  if (!code || !validVerifier(verifier)) return { ok: false, status: 400, code: "bad_token", message: "That sign-in link didn’t work. Try again." };
  const taken = await repo.takeAppCode(await sha256Hex(`${secret}:app:${code}`), now);
  if (!taken.ok) {
    const replayed = taken.error === "replayed";
    const expired = taken.error === "expired";
    return {
      ok: false,
      status: 401,
      code: replayed ? "replayed" : expired ? "expired" : "bad_token",
      message: replayed
        ? "That sign-in was already used. Try again."
        : expired
          ? "That sign-in expired. Try again."
          : "That sign-in link didn’t work. Try again.",
    };
  }
  const expected = await pkceChallenge(verifier);
  if (!safeEqual(expected, taken.code.codeChallenge)) {
    return { ok: false, status: 401, code: "bad_token", message: "That sign-in link didn’t work. Try again." };
  }
  const user = await repo.findUserById(taken.code.userId);
  if (!user) return { ok: false, status: 401, code: "bad_token", message: "That sign-in link didn’t work. Try again." };
  const tokens = await issueSession(repo, user, deviceName, secret, accessTtl, refreshTtl, now);
  return { ok: true, tokens };
}

export function nameFromAppleForm(value: unknown): string | null {
  if (typeof value !== "string" || !value.trim()) return null;
  try {
    const parsed = JSON.parse(value) as { name?: { firstName?: unknown; lastName?: unknown } };
    const first = typeof parsed.name?.firstName === "string" ? parsed.name.firstName : "";
    const last = typeof parsed.name?.lastName === "string" ? parsed.name.lastName : "";
    return cleanName(`${first} ${last}`);
  } catch {
    return null;
  }
}

export function configuredDownload(env: Env): string | null {
  const raw = env.DOWNLOAD_URL?.trim() ?? "";
  if (!raw) return null;
  try {
    const url = new URL(raw);
    if (url.protocol !== "https:") return null;
    return url.toString();
  } catch {
    return null;
  }
}
