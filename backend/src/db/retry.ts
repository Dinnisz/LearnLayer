import { log } from "../log";
import type { Repo } from "../types";

/**
 * Neon puts the database to sleep after a few idle minutes, and the first query that finds a dead connection while it
 * wakes up fails: a student got a 500 in the very second it was starting (2026-12-30). Reads are safe to ask again, so
 * they are. A write is never repeated, because it may have gone through before the connection was lost. Every signed-in
 * request reads the account first, so by the time it writes the database is awake.
 */
const READS: ReadonlySet<keyof Repo> = new Set<keyof Repo>([
  "findUserByEmail",
  "findUserById",
  "latestLiveCode",
  "findSessionByHash",
  "getSubscription",
  "findUserIdByPaddleCustomer",
  "usageTotals",
  "hasPaddleEvent",
  "findIdentity",
  "findWebSessionByHash",
  "findPromoCode",
  "findPromoCodeByDiscount",
  "listDevices",
  "isDeviceActive",
  "listConsents",
  "listMemoryBlobs",
  "listDeviceKeys",
]);

/** The waits before the second and the third try. Neon starts in about half a second. */
const WAITS_MS = [200, 800];

/** SQLSTATE classes about the connection or the server, not the query: 08, 53, 57 and 58. */
const SERVER_CLASSES = new Set(["08", "53", "57", "58"]);

/** Drizzle wraps the driver's error, and its own message carries the query's values: only the innermost is looked at. */
function innermost(error: unknown): { code: string; message: string } {
  let current = error;
  for (let depth = 0; depth < 5 && current instanceof Error && current.cause instanceof Error; depth += 1) current = current.cause;
  const code = (current as { code?: unknown } | null)?.code;
  return { code: typeof code === "string" ? code : "", message: current instanceof Error ? current.message : "" };
}

/** True when the connection failed; false when the database answered and refused the query, or the code has a bug. */
export function isConnectionFailure(error: unknown): boolean {
  const { code, message } = innermost(error);
  if (/^[0-9A-Z]{5}$/.test(code) && /^\d/.test(code)) return SERVER_CLASSES.has(code.slice(0, 2));
  if (/^(CONNECTION_|CONNECT_TIMEOUT|ECONN|ETIMEDOUT|EPIPE)/.test(code)) return true;
  return /connection|socket|network|timed? ?out/i.test(message);
}

export function retryReads(repo: Repo, wait = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms))): Repo {
  return new Proxy(repo, {
    get(target, name, receiver) {
      const method: unknown = Reflect.get(target, name, receiver);
      if (typeof method !== "function" || !READS.has(name as keyof Repo)) return method;
      return async (...args: unknown[]) => {
        for (let attempt = 0; ; attempt += 1) {
          try {
            return await method.apply(target, args);
          } catch (error) {
            const pause = WAITS_MS[attempt];
            if (pause === undefined || !isConnectionFailure(error)) throw error;
            log("db.retry", { read: String(name), attempt: attempt + 1, code: innermost(error).code }, "warn");
            await wait(pause);
          }
        }
      };
    },
  });
}
