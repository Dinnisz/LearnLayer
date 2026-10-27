/** One JSON line per event. Never pass tokens, codes, or request bodies. */
export function log(event: string, fields: Record<string, unknown> = {}): void {
  const line = {
    ts: new Date().toISOString(),
    event,
    ...fields,
  };
  console.log(JSON.stringify(line));
}

export function emailDomain(email: string): string {
  const at = email.lastIndexOf("@");
  return at >= 0 ? email.slice(at + 1).toLowerCase() : "";
}
