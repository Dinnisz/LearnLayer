/** One JSON line per event. Never pass tokens, codes, or request bodies. */
export type Level = "info" | "warn" | "error" | "alert";

export function log(event: string, fields: Record<string, unknown> = {}, level: Level = "info"): void {
  const line = {
    ts: new Date().toISOString(),
    level,
    event,
    ...fields,
  };
  const text = JSON.stringify(line);
  if (level === "error" || level === "alert") console.error(text);
  else console.log(text);
}

export function emailDomain(email: string): string {
  const at = email.lastIndexOf("@");
  return at >= 0 ? email.slice(at + 1).toLowerCase() : "";
}

/**
 * Logs at level "alert" and, when ALERT_WEBHOOK_URL is set, posts the same JSON there
 * (Slack/Discord-compatible `text` field). Workers Logs / Logpush can also alert on
 * `level = "alert"` without the webhook. Delivery failures never break the request.
 */
export function alert(
  env: { ALERT_WEBHOOK_URL?: string },
  event: string,
  fields: Record<string, unknown> = {},
  ctx?: { waitUntil(promise: Promise<unknown>): void },
): void {
  log(event, fields, "alert");
  const url = env.ALERT_WEBHOOK_URL;
  if (!url || !url.startsWith("https://")) return;
  const send = fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ text: `LearnLayer alert: ${event}`, event, ...fields }),
  }).catch(() => undefined);
  if (ctx) ctx.waitUntil(send);
}
