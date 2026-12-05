import { safeNextPath } from "./next-path";

export function csrf(): string {
  const match = document.cookie.match(/(?:^|; )ll_csrf=([^;]*)/);
  return match ? decodeURIComponent(match[1]) : "";
}

export async function api(path: string, init: RequestInit = {}): Promise<Response> {
  const headers = new Headers(init.headers);
  if (init.body && !headers.has("content-type")) headers.set("content-type", "application/json");
  const method = (init.method ?? "GET").toUpperCase();
  if (method !== "GET" && method !== "HEAD") {
    const token = csrf();
    if (token) headers.set("x-csrf-token", token);
  }
  return fetch(path, { ...init, headers, credentials: "same-origin" });
}

export function errorCode(body: unknown): string {
  if (!body || typeof body !== "object" || !("error" in body)) return "network";
  const code = (body as { error?: { code?: unknown } }).error?.code;
  return typeof code === "string" ? code : "network";
}

export function fill(template: string, values: Record<string, string | number>): string {
  return template.replace(/\{(\w+)\}/g, (_, key: string) => String(values[key] ?? ""));
}

/** Query the OAuth start endpoints understand. `state` on the page is the app's PKCE state. */
export function handoffQuery(): URLSearchParams {
  const current = new URLSearchParams(location.search);
  const start = new URLSearchParams();
  const challenge = current.get("code_challenge");
  const state = current.get("state");
  const redirect = current.get("redirect_uri");
  const next = current.get("next");
  if (challenge) start.set("code_challenge", challenge);
  if (state) start.set("app_state", state);
  if (redirect) start.set("redirect_uri", redirect);
  const nextPath = safeNextPath(next);
  if (nextPath) start.set("next", nextPath);
  return start;
}

export function safeNext(fallback: string): string {
  return safeNextPath(new URLSearchParams(location.search).get("next")) ?? fallback;
}

export function paddleHost(url: string): boolean {
  try {
    const parsed = new URL(url);
    const host = parsed.hostname.toLowerCase();
    return parsed.protocol === "https:" && (host === "paddle.com" || host.endsWith(".paddle.com"));
  } catch {
    return false;
  }
}

export function readCopy<T>(id: string): T {
  const node = document.getElementById(id);
  return JSON.parse(node?.textContent || "{}") as T;
}
