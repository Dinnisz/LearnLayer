import { describe, expect, it, vi } from "vitest";
import { isConnectionFailure, retryReads } from "../src/db/retry";
import type { Repo } from "../src/types";

const coded = (code: string, message = "failed") => Object.assign(new Error(message), { code });
/** What Drizzle throws: the driver's error inside its own. */
const wrapped = (cause: Error) => new Error("Failed query: select ... params: someone@example.com", { cause });
const noWait = async () => {};

function repoWith(methods: Partial<Record<keyof Repo, unknown>>): Repo {
  return methods as unknown as Repo;
}

describe("a database that is waking up", () => {
  it("asks a read again until it answers", async () => {
    const user = { id: "u1" };
    const find = vi
      .fn()
      .mockRejectedValueOnce(wrapped(coded("CONNECTION_CLOSED")))
      .mockRejectedValueOnce(wrapped(coded("57P03")))
      .mockResolvedValue(user);
    const repo = retryReads(repoWith({ findUserById: find }), noWait);
    expect(await repo.findUserById("u1")).toBe(user);
    expect(find).toHaveBeenCalledTimes(3);
    expect(find).toHaveBeenLastCalledWith("u1");
  });

  it("gives up after three tries, with the database's error", async () => {
    const failure = coded("CONNECT_TIMEOUT");
    const find = vi.fn().mockRejectedValue(failure);
    await expect(retryReads(repoWith({ findUserById: find }), noWait).findUserById("u1")).rejects.toBe(failure);
    expect(find).toHaveBeenCalledTimes(3);
  });

  it("never repeats a write", async () => {
    const reserve = vi.fn().mockRejectedValue(coded("CONNECTION_CLOSED"));
    const repo = retryReads(repoWith({ deleteUsage: reserve }), noWait);
    await expect(repo.deleteUsage("x")).rejects.toThrow();
    expect(reserve).toHaveBeenCalledTimes(1);
  });

  it("never repeats a read the database refused", async () => {
    const find = vi.fn().mockRejectedValue(wrapped(coded("42P01", "relation does not exist")));
    await expect(retryReads(repoWith({ findUserById: find }), noWait).findUserById("u1")).rejects.toThrow();
    expect(find).toHaveBeenCalledTimes(1);
  });

  it("tells a lost connection from a refused query or a bug", () => {
    for (const code of ["CONNECTION_ENDED", "ECONNRESET", "08006", "57P01", "58000"]) expect(isConnectionFailure(coded(code))).toBe(true);
    expect(isConnectionFailure(new Error("Network connection lost."))).toBe(true);
    for (const code of ["23505", "42703", "22P02"]) expect(isConnectionFailure(coded(code, "connection"))).toBe(false);
    expect(isConnectionFailure(new TypeError("x is not a function"))).toBe(false);
  });
});
