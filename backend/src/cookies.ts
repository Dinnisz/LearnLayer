import type { Env } from "./types";

export function readCookie(header: string | undefined, name: string): string | null {
  if (!header) return null;
  for (const part of header.split(";")) {
    const trimmed = part.trim();
    const index = trimmed.indexOf("=");
    if (index <= 0) continue;
    if (trimmed.slice(0, index) !== name) continue;
    try {
      return decodeURIComponent(trimmed.slice(index + 1));
    } catch {
      return null;
    }
  }
  return null;
}

export function cookieSecure(env: Env, requestUrl: string): boolean {
  const configured = env.SITE_ORIGIN?.trim();
  if (configured) return configured.startsWith("https://");
  return requestUrl.startsWith("https://");
}

export function sessionCookies(sessionSecret: string, csrf: string, secure: boolean, maxAge = 30 * 24 * 60 * 60): string[] {
  return [bake("ll_session", sessionSecret, { maxAge, httpOnly: true, secure }), bake("ll_csrf", csrf, { maxAge, httpOnly: false, secure })];
}

export function clearSessionCookies(secure: boolean): string[] {
  return [bake("ll_session", "", { maxAge: 0, httpOnly: true, secure }), bake("ll_csrf", "", { maxAge: 0, httpOnly: false, secure })];
}

function bake(name: string, value: string, opts: { maxAge: number; httpOnly: boolean; secure: boolean }): string {
  const parts = [`${name}=${encodeURIComponent(value)}`, "Path=/", "SameSite=Lax", `Max-Age=${opts.maxAge}`];
  if (opts.httpOnly) parts.push("HttpOnly");
  if (opts.secure) parts.push("Secure");
  return parts.join("; ");
}

export function corsHeaders(env: Env, origin: string | undefined): Record<string, string> | null {
  const allowed = env.SITE_ORIGIN?.trim().replace(/\/$/, "");
  if (!allowed || !origin || origin !== allowed) return null;
  return {
    "access-control-allow-origin": origin,
    "access-control-allow-credentials": "true",
    "access-control-allow-headers": "authorization, content-type, x-csrf-token",
    "access-control-allow-methods": "GET, POST, DELETE, OPTIONS",
    vary: "Origin",
  };
}

export function publicOrigin(env: Env, requestUrl: string): string {
  const configured = env.SITE_ORIGIN?.trim().replace(/\/$/, "");
  if (configured) return configured;
  const url = new URL(requestUrl);
  return `${url.protocol}//${url.host}`;
}
