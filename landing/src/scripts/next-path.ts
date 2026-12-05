/**
 * A path on this same site to open after signing in, or null (ronda 2, N1). Browsers drop tabs and line breaks inside
 * a URL and read a backslash as a slash, so "/<tab>/evil.example" or "/<backslash>evil.example" would leave the site:
 * any control character or backslash is refused, and what is left must resolve to the same origin. Keep in step with
 * backend/src/accounts.ts (safeNextPath).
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
