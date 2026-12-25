import {
  appRedirectFor,
  createWebSession,
  issueSession,
  linkSignIn,
  loginPath,
  nameFromAppleForm,
  readHandoff,
  safeNext,
  type Handoff,
  type TokenBody,
} from "./accounts";
import { loadConfig } from "./config";
import { countSignup, normalizeCode } from "./growth";
import { randomToken, sha256Hex } from "./crypto";
import { emailDomain, log } from "./log";
import { cleanName, nonceMatches, verifyOidcToken, type OidcClaims } from "./oidc";
import { pkceChallenge } from "./pkce";
import { publicOrigin } from "./cookies";
import type { Env, Repo } from "./types";

const googleCerts = "https://www.googleapis.com/oauth2/v3/certs";
const appleCerts = "https://appleid.apple.com/auth/keys";
const googleIssuers = ["https://accounts.google.com", "accounts.google.com"];
const appleIssuer = "https://appleid.apple.com";

export function googleConfigured(env: Env): boolean {
  return Boolean(env.GOOGLE_CLIENT_ID?.trim());
}

export function appleConfigured(env: Env): boolean {
  return Boolean(env.APPLE_SERVICES_ID?.trim() || env.APPLE_BUNDLE_ID?.trim());
}

export function appleWebConfigured(env: Env): boolean {
  return Boolean(env.APPLE_SERVICES_ID?.trim());
}

export function providerFlags(env: Env) {
  return { google: googleConfigured(env), apple: appleWebConfigured(env), email: true };
}

interface StartInput {
  lang?: unknown;
  next?: unknown;
  codeChallenge?: unknown;
  appState?: unknown;
  redirectUri?: unknown;
  /** The influencer code the visitor came with, if any. */
  promo?: unknown;
}

export async function beginOAuth(
  env: Env,
  repo: Repo,
  provider: "apple" | "google",
  input: StartInput,
  requestUrl: string,
  now: Date,
): Promise<{ ok: true; url: string } | { ok: false; status: number; code: string; message: string; location: string }> {
  const ready = provider === "google" ? googleConfigured(env) : appleWebConfigured(env);
  const back = `${loginPath(input.lang)}?error=not_configured&provider=${provider}`;
  if (!ready) {
    return { ok: false, status: 501, code: "not_configured", message: signInLabel(provider) + " is not configured.", location: back };
  }
  const handoff = readHandoff(
    { codeChallenge: input.codeChallenge, appState: input.appState, redirectUri: input.redirectUri },
    env,
  );
  if (!handoff) {
    return {
      ok: false,
      status: 400,
      code: "bad_request",
      message: "That sign-in link didn’t work. Try again.",
      location: `${loginPath(input.lang)}?error=bad_request`,
    };
  }
  const origin = publicOrigin(env, requestUrl);
  // The influencer code travels in the state, which only counts if its hash was stored here: no cookie, no column.
  const promo = normalizeCode(input.promo);
  const state = promo ? `${randomToken(24)}.${promo}` : randomToken(24);
  const nonce = randomToken(24);
  const verifier = provider === "google" ? randomToken(32) : null;
  await repo.insertOAuthState({
    stateHash: await sha256Hex(`${env.AUTH_SECRET}:state:${state}`),
    provider,
    nonce,
    codeVerifier: verifier,
    codeChallenge: handoff.codeChallenge,
    appRedirect: handoff.redirectUri,
    appState: handoff.appState,
    nextPath: safeNext(input.next),
    lang: input.lang === "en" ? "en" : "pt",
    expiresAt: new Date(now.getTime() + 10 * 60 * 1000),
  });
  const url = provider === "google"
    ? await googleAuthorizeURL(env, origin, state, nonce, verifier ?? "")
    : appleAuthorizeURL(env, origin, state, nonce);
  return { ok: true, url };
}

function promoFromState(state: string): string | null {
  return state.split(".")[1] ?? null;
}

export interface BrowserSuccess {
  ok: true;
  location: string;
  session: { secret: string; csrf: string };
  userId: string;
}

export async function finishGoogle(
  env: Env,
  repo: Repo,
  query: URLSearchParams,
  requestUrl: string,
  now: Date,
): Promise<BrowserSuccess | { ok: false; location: string }> {
  const secret = env.AUTH_SECRET ?? "";
  if (!googleConfigured(env) || !secret) return { ok: false, location: `${loginPath(null)}?error=not_configured&provider=google` };
  const code = query.get("code") ?? "";
  const state = query.get("state") ?? "";
  if (!code || !state) return { ok: false, location: `${loginPath(null)}?error=bad_token&provider=google` };
  const stored = await repo.consumeOAuthState(await sha256Hex(`${secret}:state:${state}`), now);
  if (!stored || stored.provider !== "google" || !stored.codeVerifier) return { ok: false, location: `${loginPath(stored?.lang)}?error=bad_token&provider=google` };
  const origin = publicOrigin(env, requestUrl);
  const redirectUri = `${origin}/v1/auth/google/callback`;
  const idToken = await exchangeGoogleCode(env, code, stored.codeVerifier, redirectUri);
  if (!idToken) return { ok: false, location: `${loginPath(stored.lang)}?error=bad_token&provider=google` };
  const accepted = await acceptIdentity(env, repo, secret, "google", idToken, stored.nonce, null, now);
  if (!accepted.ok) return { ok: false, location: `${loginPath(stored.lang)}?error=${accepted.code}&provider=google` };
  if (accepted.created) await countSignup(repo, promoFromState(state), now);
  const session = await createWebSession(repo, accepted.user.id, secret, now);
  const handoff: Handoff = {
    codeChallenge: stored.codeChallenge,
    appState: stored.appState,
    redirectUri: stored.appRedirect,
  };
  const appUrl = await appRedirectFor(repo, accepted.user, handoff, secret, now);
  log("auth.google", { userId: accepted.user.id, domain: emailDomain(accepted.user.email), relay: false });
  return { ok: true, location: appUrl ?? stored.nextPath ?? "/account", session, userId: accepted.user.id };
}

export async function finishApple(
  env: Env,
  repo: Repo,
  form: Record<string, string>,
  now: Date,
): Promise<BrowserSuccess | { ok: false; location: string }> {
  const secret = env.AUTH_SECRET ?? "";
  if (!appleWebConfigured(env) || !secret) return { ok: false, location: `${loginPath(null)}?error=not_configured&provider=apple` };
  const state = form.state ?? "";
  const stored = state && secret ? await repo.consumeOAuthState(await sha256Hex(`${secret}:state:${state}`), now) : null;
  const lang = stored?.lang;
  if (form.error) return { ok: false, location: `${loginPath(lang)}?error=cancelled&provider=apple` };
  const idToken = form.id_token ?? "";
  if (!state || !idToken || !stored || stored.provider !== "apple") return { ok: false, location: `${loginPath(lang)}?error=bad_token&provider=apple` };
  const accepted = await acceptIdentity(env, repo, secret, "apple", idToken, stored.nonce, nameFromAppleForm(form.user), now);
  if (!accepted.ok) return { ok: false, location: `${loginPath(lang)}?error=${accepted.code}&provider=apple` };
  if (accepted.created) await countSignup(repo, promoFromState(state), now);
  const session = await createWebSession(repo, accepted.user.id, secret, now);
  const appUrl = await appRedirectFor(repo, accepted.user, {
    codeChallenge: stored.codeChallenge,
    appState: stored.appState,
    redirectUri: stored.appRedirect,
  }, secret, now);
  log("auth.apple", {
    userId: accepted.user.id,
    domain: emailDomain(accepted.user.email),
    relay: accepted.user.email.endsWith("@privaterelay.appleid.com"),
    teamConfigured: Boolean(env.APPLE_TEAM_ID?.trim()),
  });
  return { ok: true, location: appUrl ?? stored.nextPath ?? "/account", session, userId: accepted.user.id };
}

export async function acceptPostedIdentity(
  env: Env,
  repo: Repo,
  provider: "apple" | "google",
  token: string,
  nonce: string,
  name: string | null,
  deviceName: string,
  handoff: Handoff | null,
  now: Date,
): Promise<{ ok: true; tokens: TokenBody; redirect: string | null } | { ok: false; status: number; code: string; message: string }> {
  const secret = env.AUTH_SECRET ?? "";
  if (!secret) return { ok: false, status: 500, code: "misconfigured", message: "Auth is not configured." };
  const accepted = await acceptIdentity(env, repo, secret, provider, token, nonce, name, now);
  if (!accepted.ok) return accepted;
  const config = loadConfig(env);
  const tokens = await issueSession(repo, accepted.user, deviceName, secret, config.accessTtlSeconds, config.refreshTtlSeconds, now);
  const redirect = handoff ? await appRedirectFor(repo, accepted.user, handoff, secret, now) : null;
  return { ok: true, tokens, redirect };
}

async function acceptIdentity(
  env: Env,
  repo: Repo,
  secret: string,
  provider: "apple" | "google",
  token: string,
  nonce: string | null,
  name: string | null,
  now: Date,
): Promise<{ ok: true; user: import("./types").User; created: boolean } | { ok: false; status: number; code: string; message: string }> {
  const audiences = provider === "google" ? [env.GOOGLE_CLIENT_ID?.trim() ?? ""].filter(Boolean) : appleAudiences(env);
  const verified = await verifyOidcToken(token, {
    jwksUrl: provider === "google" ? googleCerts : appleCerts,
    issuers: provider === "google" ? googleIssuers : [appleIssuer],
    audiences,
    nowSeconds: Math.floor(now.getTime() / 1000),
  });
  if (!verified.ok) {
    return {
      ok: false,
      status: 401,
      code: verified.error,
      message: verified.error === "expired" ? "That sign-in expired. Try again." : "That sign-in didn’t work. Try again.",
    };
  }
  if (nonce && !(await nonceMatches(verified.claims.nonce, nonce))) {
    return { ok: false, status: 401, code: "bad_token", message: "That sign-in didn’t work. Try again." };
  }
  if (provider === "google" && verified.claims.azp && verified.claims.azp !== env.GOOGLE_CLIENT_ID?.trim()) {
    return { ok: false, status: 401, code: "bad_token", message: "That sign-in didn’t work. Try again." };
  }
  const emailCheck = providerEmail(provider, verified.claims);
  if (!emailCheck.ok) return emailCheck;
  const replay = await repo.takeAuthToken(await sha256Hex(`${secret}:idt:${token}`), new Date(verified.claims.exp * 1000), now);
  if (replay === "replayed") {
    return { ok: false, status: 401, code: "replayed", message: "That sign-in was already used. Try again." };
  }
  const linked = await linkSignIn(repo, {
    provider,
    subject: verified.claims.sub,
    email: emailCheck.email,
    emailVerified: emailCheck.email ? emailCheck.verified : true,
    name: name ?? verified.claims.name,
    now,
  });
  if (!linked.ok) {
    const code = linked.code === "unverified" ? "unverified_email" : "bad_token";
    const message = linked.code === "need_email"
      ? "Apple didn’t share an email for this account. Try again and share your email."
      : linked.code === "unverified"
        ? "That email isn’t verified yet."
        : "That sign-in didn’t work. Try again.";
    return { ok: false, status: 401, code, message };
  }
  return { ok: true, user: linked.user, created: linked.created };
}

function providerEmail(
  provider: "apple" | "google",
  claims: OidcClaims,
): { ok: true; email: string | null; verified: boolean } | { ok: false; status: number; code: string; message: string } {
  const email = normalize(claims.email);
  if (provider === "google") {
    if (!email || !claims.emailVerified) {
      return { ok: false, status: 401, code: "unverified_email", message: "That email isn’t verified yet." };
    }
    return { ok: true, email, verified: true };
  }
  if (email && !claims.emailVerified) {
    return { ok: false, status: 401, code: "unverified_email", message: "That email isn’t verified yet." };
  }
  return { ok: true, email, verified: Boolean(email && claims.emailVerified) };
}

function normalize(value: string | null): string | null {
  if (!value) return null;
  const email = value.trim().toLowerCase();
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return null;
  return email;
}

function appleAudiences(env: Env): string[] {
  return [env.APPLE_SERVICES_ID, env.APPLE_BUNDLE_ID].map((value) => value?.trim() ?? "").filter(Boolean);
}

function signInLabel(provider: "apple" | "google"): string {
  return provider === "apple" ? "Sign in with Apple" : "Sign in with Google";
}

async function googleAuthorizeURL(env: Env, origin: string, state: string, nonce: string, verifier: string): Promise<string> {
  const redirectUri = `${origin}/v1/auth/google/callback`;
  const url = new URL("https://accounts.google.com/o/oauth2/v2/auth");
  url.searchParams.set("client_id", env.GOOGLE_CLIENT_ID ?? "");
  url.searchParams.set("redirect_uri", redirectUri);
  url.searchParams.set("response_type", "code");
  url.searchParams.set("scope", "openid email profile");
  url.searchParams.set("code_challenge", await pkceChallenge(verifier));
  url.searchParams.set("code_challenge_method", "S256");
  url.searchParams.set("nonce", nonce);
  url.searchParams.set("state", state);
  url.searchParams.set("prompt", "select_account");
  return url.toString();
}

function appleAuthorizeURL(env: Env, origin: string, state: string, nonce: string): string {
  const redirectUri = `${origin}/v1/auth/apple/callback`;
  const url = new URL("https://appleid.apple.com/auth/authorize");
  url.searchParams.set("client_id", env.APPLE_SERVICES_ID ?? "");
  url.searchParams.set("redirect_uri", redirectUri);
  url.searchParams.set("response_type", "code id_token");
  url.searchParams.set("response_mode", "form_post");
  url.searchParams.set("scope", "name email");
  url.searchParams.set("state", state);
  url.searchParams.set("nonce", nonce);
  return url.toString();
}

export function postedName(value: unknown): string | null {
  return typeof value === "string" ? cleanName(value) : null;
}

async function exchangeGoogleCode(env: Env, code: string, verifier: string, redirectUri: string): Promise<string | null> {
  const body = new URLSearchParams({
    code,
    client_id: env.GOOGLE_CLIENT_ID ?? "",
    redirect_uri: redirectUri,
    grant_type: "authorization_code",
    code_verifier: verifier,
  });
  const secret = env.GOOGLE_CLIENT_SECRET?.trim();
  if (secret) body.set("client_secret", secret);
  try {
    const response = await fetch("https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded", accept: "application/json" },
      body,
    });
    if (!response.ok) {
      log("auth.google.exchange", { status: response.status });
      return null;
    }
    const payload = (await response.json()) as { id_token?: unknown };
    return typeof payload.id_token === "string" ? payload.id_token : null;
  } catch {
    log("auth.google.exchange", { status: 0 });
    return null;
  }
}
