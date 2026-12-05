import { base64UrlToBytes, safeEqual } from "./crypto";
import { log } from "./log";

type RemoteJwk = JsonWebKey & { kid?: string };

const cache = new Map<string, { expires: number; byKid: Map<string, RemoteJwk> }>();
const cacheTtlMs = 60 * 60 * 1000;
/**
 * A token whose key id is not in the cached JWKS makes the server fetch the JWKS again (keys rotate), but at most once a
 * minute per provider (ronda 2, B14): otherwise every made-up kid is a request to Google or Apple.
 */
const forceRefreshEveryMs = 60 * 1000;
const lastForced = new Map<string, number>();
const skewSeconds = 60;

export interface OidcClaims {
  sub: string;
  email: string | null;
  emailVerified: boolean;
  name: string | null;
  nonce: string | null;
  exp: number;
  azp: string | null;
}

export interface OidcOptions {
  jwksUrl: string;
  issuers: string[];
  audiences: string[];
  nowSeconds?: number;
}

export type OidcResult = { ok: true; claims: OidcClaims } | { ok: false; error: "bad_token" | "expired" };

export function clearOidcCache(): void {
  cache.clear();
  lastForced.clear();
}

/** Verifies an RS256 identity token against a provider JWKS. `none` and HMAC algorithms are rejected. */
export async function verifyOidcToken(token: string, options: OidcOptions): Promise<OidcResult> {
  if (token.length < 20 || token.length > 8192) return { ok: false, error: "bad_token" };
  const parts = token.split(".");
  if (parts.length !== 3) return { ok: false, error: "bad_token" };
  const [encodedHeader, encodedPayload, encodedSignature] = parts;
  let header: { alg?: unknown; kid?: unknown };
  let payload: Record<string, unknown>;
  try {
    header = JSON.parse(new TextDecoder().decode(base64UrlToBytes(encodedHeader))) as { alg?: unknown; kid?: unknown };
    payload = JSON.parse(new TextDecoder().decode(base64UrlToBytes(encodedPayload))) as Record<string, unknown>;
  } catch {
    return { ok: false, error: "bad_token" };
  }
  if (header.alg !== "RS256" || typeof header.kid !== "string" || !header.kid) return { ok: false, error: "bad_token" };
  const signature = base64UrlToBytes(encodedSignature);
  const key = await lookupKey(options.jwksUrl, header.kid);
  if (!key) return { ok: false, error: "bad_token" };
  const signed = new TextEncoder().encode(`${encodedHeader}.${encodedPayload}`);
  const valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, signature, signed);
  if (!valid) return { ok: false, error: "bad_token" };

  const now = options.nowSeconds ?? Math.floor(Date.now() / 1000);
  const exp = payload.exp;
  const iat = payload.iat;
  const nbf = payload.nbf;
  if (typeof exp !== "number" || exp + skewSeconds <= now) return { ok: false, error: "expired" };
  if (typeof iat === "number" && (iat > now + skewSeconds || exp - iat > 2 * 60 * 60)) return { ok: false, error: "bad_token" };
  if (typeof nbf === "number" && nbf > now + skewSeconds) return { ok: false, error: "bad_token" };
  if (typeof payload.iss !== "string" || !options.issuers.includes(payload.iss)) return { ok: false, error: "bad_token" };
  if (!audienceMatches(payload.aud, options.audiences)) return { ok: false, error: "bad_token" };
  if (typeof payload.sub !== "string" || payload.sub.length < 1 || payload.sub.length > 255) return { ok: false, error: "bad_token" };

  return {
    ok: true,
    claims: {
      sub: payload.sub,
      email: typeof payload.email === "string" ? payload.email : null,
      emailVerified: payload.email_verified === true || payload.email_verified === "true",
      name: personName(payload),
      nonce: typeof payload.nonce === "string" ? payload.nonce : null,
      exp,
      azp: typeof payload.azp === "string" ? payload.azp : null,
    },
  };
}

/** Apple's native request sends the SHA-256 hex of the raw nonce. The web flow echoes the raw nonce. */
export async function nonceMatches(claim: string | null, rawNonce: string): Promise<boolean> {
  if (!claim || !rawNonce) return false;
  if (safeEqual(claim, rawNonce)) return true;
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(rawNonce));
  const hex = [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
  return safeEqual(claim, hex);
}

function personName(payload: Record<string, unknown>): string | null {
  const full = typeof payload.name === "string" ? payload.name : "";
  const given = typeof payload.given_name === "string" ? payload.given_name : "";
  const family = typeof payload.family_name === "string" ? payload.family_name : "";
  return cleanName(full || `${given} ${family}`);
}

export function cleanName(value: string | null | undefined): string | null {
  if (!value) return null;
  const name = value.replace(/\s+/g, " ").trim();
  if (!name || name.length > 80) return null;
  return name;
}

function audienceMatches(aud: unknown, expected: string[]): boolean {
  const values = Array.isArray(aud) ? aud : [aud];
  return values.some((value) => typeof value === "string" && expected.includes(value));
}

async function lookupKey(url: string, kid: string): Promise<CryptoKey | null> {
  const first = await keysFor(url, false);
  let jwk = first?.get(kid);
  if (!jwk && Date.now() - (lastForced.get(url) ?? -Infinity) >= forceRefreshEveryMs) {
    lastForced.set(url, Date.now());
    jwk = (await keysFor(url, true))?.get(kid);
  }
  if (!jwk) return null;
  try {
    return await crypto.subtle.importKey(
      "jwk",
      { kty: jwk.kty, n: jwk.n, e: jwk.e, alg: "RS256", ext: true },
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["verify"],
    );
  } catch {
    return null;
  }
}

async function keysFor(url: string, force: boolean): Promise<Map<string, RemoteJwk> | null> {
  const cached = cache.get(url);
  if (!force && cached && cached.expires > Date.now()) return cached.byKid;
  try {
    const response = await fetch(url, { headers: { accept: "application/json" } });
    if (!response.ok) {
      log("oidc.jwks", { host: new URL(url).host, status: response.status });
      return cached?.byKid ?? null;
    }
    const body = (await response.json()) as { keys?: RemoteJwk[] };
    const byKid = new Map<string, RemoteJwk>();
    for (const key of body.keys ?? []) {
      if (key.kid && key.kty === "RSA" && key.n && key.e) byKid.set(key.kid, key);
    }
    if (byKid.size === 0) return cached?.byKid ?? null;
    cache.set(url, { expires: Date.now() + cacheTtlMs, byKid });
    return byKid;
  } catch {
    log("oidc.jwks", { host: safeHost(url), status: 0 });
    return cached?.byKid ?? null;
  }
}

function safeHost(url: string): string {
  try {
    return new URL(url).host;
  } catch {
    return "";
  }
}
