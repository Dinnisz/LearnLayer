// Influencer links look like /?code=ANA20 (any page). The code is remembered for 30 days in this
// browser so it still applies when the visitor reads the pricing page and buys later.

const KEY = "ll_code";
const TTL_MS = 30 * 24 * 60 * 60 * 1000;
const CODE = /^[A-Za-z0-9]{3,24}$/;

export function rememberCodeFromUrl(): void {
  const code = new URLSearchParams(location.search).get("code")?.trim();
  if (!code || !CODE.test(code)) return;
  try {
    localStorage.setItem(KEY, JSON.stringify({ code: code.toUpperCase(), at: Date.now() }));
  } catch {
    // Private mode or blocked storage: the code still works from the URL on the checkout page.
  }
}

export function savedCode(): string | null {
  const fromUrl = new URLSearchParams(location.search).get("code")?.trim();
  if (fromUrl && CODE.test(fromUrl)) return fromUrl.toUpperCase();
  try {
    const raw = localStorage.getItem(KEY);
    if (!raw) return null;
    const saved = JSON.parse(raw) as { code?: string; at?: number };
    if (typeof saved.code !== "string" || !CODE.test(saved.code) || !saved.at || Date.now() - saved.at > TTL_MS) return null;
    return saved.code;
  } catch {
    return null;
  }
}

/** The same link with the visitor's code on it, for a link that is opened on another device. */
export function withSavedCode(url: URL): URL {
  const code = savedCode();
  if (code) url.searchParams.set("code", code);
  return url;
}

export function forgetCode(): void {
  try {
    localStorage.removeItem(KEY);
  } catch {
    // Nothing to clear.
  }
}
