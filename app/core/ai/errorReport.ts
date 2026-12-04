// Error reports from the app's windows to the LearnLayer API (`POST /v1/client-errors`, logged in Workers Logs), so a
// crash on a student's computer is seen without them writing in. A report is technical only: the error's message, the
// top of its stack with file names (no folders), the app version, the system and the window. Never the text of a
// question, an explanation or anything from the account, and the message is cleaned of emails, paths and numbers before
// it leaves (the server cleans it again). Release builds only; at most a few per window, each message once.

export const clientErrorsPath = "/v1/client-errors";
export const maxReportsPerWindow = 5;
const maxMessage = 300;
const maxStackLines = 8;

export interface ErrorReport {
  kind: "error" | "rejection";
  message: string;
  stack: string | null;
  window: string;
  version: string;
  platform: string;
}

/** Errors that say nothing about a fault of the app: a cancelled request, the browser's own notices. */
const noise = [/^AbortError\b/, /aborted/i, /^ResizeObserver loop/, /^Script error\.?$/];

/** Removes what could point at a person: emails, URL queries, folder paths (they hold user names), long numbers. */
export function cleanText(text: string): string {
  return text
    .replace(/[^\s@]+@[^\s@]+\.[^\s@]+/g, "<email>")
    .replace(/(https?:\/\/[^\s?#"')]+)[?#][^\s"')]*/g, "$1")
    .replace(/(?:[A-Za-z]:\\|\/)(?:Users|home)[\\/][^\s"')]+/gi, "<path>")
    .replace(/\d{6,}/g, "<n>");
}

/** A stack's first lines with each location cut to its file name: `at render (Stage-ab12.js:10:5)`. */
export function cleanStack(stack: string | undefined | null): string | null {
  if (!stack) return null;
  const lines = stack
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => line && !line.startsWith("Error") && line !== "")
    .slice(0, maxStackLines)
    .map((line) => cleanText(line.replace(/(?:[a-z]+:\/\/[^\s)]*\/|\/[^\s)]*\/)([^/\s)]+:\d+:\d+)/gi, "$1")));
  return lines.length ? lines.join("\n") : null;
}

/** The message and stack of whatever was thrown, or null for noise. */
export function describeError(thrown: unknown): { message: string; stack: string | null } | null {
  let message: string;
  let stack: string | null = null;
  if (thrown instanceof Error) {
    message = `${thrown.name}: ${thrown.message}`;
    stack = cleanStack(thrown.stack);
  } else if (typeof thrown === "string") {
    message = thrown;
  } else {
    try {
      message = JSON.stringify(thrown) ?? String(thrown);
    } catch {
      message = String(thrown);
    }
  }
  message = cleanText(message.trim()).slice(0, maxMessage);
  if (!message || noise.some((pattern) => pattern.test(message))) return null;
  return { message, stack };
}

/** Counts this window's reports: each message once, and no more than `maxReportsPerWindow`. */
export class ReportBudget {
  private readonly sent = new Set<string>();

  take(message: string): boolean {
    if (this.sent.size >= maxReportsPerWindow || this.sent.has(message)) return false;
    this.sent.add(message);
    return true;
  }
}
