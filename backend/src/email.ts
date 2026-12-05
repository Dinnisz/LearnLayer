import { sha256Hex } from "./crypto";

/** Mailboxes where dots and +tags reach the same inbox. */
const DOTLESS = new Set(["gmail.com", "googlemail.com"]);

/**
 * One key per real mailbox: lowercased, +tag dropped, and for Gmail dots dropped
 * and googlemail folded into gmail. Used for free quotas and auth rate limits,
 * never as the address we send mail to.
 */
export function canonicalEmail(email: string): string {
  const lower = email.trim().toLowerCase();
  const at = lower.lastIndexOf("@");
  if (at <= 0) return lower;
  let local = lower.slice(0, at);
  let domain = lower.slice(at + 1);
  const plus = local.indexOf("+");
  if (plus > 0) local = local.slice(0, plus);
  if (DOTLESS.has(domain)) {
    local = local.replace(/\./g, "");
    domain = "gmail.com";
  }
  return `${local}@${domain}`;
}

/**
 * What an erased account leaves behind for the free quota (ronda 2, M1): a hash of the canonical mailbox, never
 * the address, so a new account with the same address continues the month instead of starting it again.
 */
export function mailboxKey(email: string): Promise<string> {
  return sha256Hex(`learnlayer:mailbox:${canonicalEmail(email)}`);
}
