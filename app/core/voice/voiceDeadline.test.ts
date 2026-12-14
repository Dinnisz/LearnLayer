import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { settledWithin, VoiceDeadlines, VoiceTimeout, withDeadline } from "./voiceDeadline";

beforeEach(() => vi.useFakeTimers());
afterEach(() => vi.useRealTimers());

describe("a part of the spoken turn has a limit", () => {
  it("gives the answer that comes in time", async () => {
    const answer = withDeadline("reply", 1_000, async () => "olá");
    await expect(answer).resolves.toBe("olá");
  });

  it("gives up on an answer that never comes, and stops it", async () => {
    let stopped = false;
    const answer = withDeadline("reply", 1_000, (signal) => {
      signal.addEventListener("abort", () => (stopped = true));
      return new Promise<string>(() => {});
    });
    const caught = answer.catch((error: unknown) => error);
    await vi.advanceTimersByTimeAsync(1_000);
    const error = await caught;
    expect(error).toBeInstanceOf(VoiceTimeout);
    expect((error as VoiceTimeout).part).toBe("reply");
    expect(stopped).toBe(true);
  });

  it("stops at once when the turn is stopped (Esc), without waiting for the limit", async () => {
    const turn = new AbortController();
    let stopped = false;
    const answer = withDeadline(
      "transcription",
      20_000,
      (signal) => {
        signal.addEventListener("abort", () => (stopped = true));
        return new Promise<string>(() => {});
      },
      turn.signal,
    );
    const caught = answer.catch((error: unknown) => error);
    turn.abort();
    const error = await caught;
    expect(error).not.toBeInstanceOf(VoiceTimeout);
    expect(stopped).toBe(true);
  });

  it("passes on the part's own failure", async () => {
    const answer = withDeadline("reply", 1_000, async () => {
      throw new Error("offline");
    });
    await expect(answer).rejects.toThrow("offline");
  });
});

describe("a wait that may never settle", () => {
  it("goes on with the fallback after the time given", async () => {
    const waited = settledWithin(new Promise<boolean>(() => {}), 500, false);
    await vi.advanceTimersByTimeAsync(500);
    await expect(waited).resolves.toBe(false);
  });

  it("keeps a value that comes in time, and a failure becomes the fallback", async () => {
    await expect(settledWithin(Promise.resolve(true), 500, false)).resolves.toBe(true);
    await expect(settledWithin(Promise.reject(new Error("no")), 500, false)).resolves.toBe(false);
  });
});

describe("how long an answer may take to be said", () => {
  it("grows with the answer and always leaves a margin", () => {
    expect(VoiceDeadlines.speakingMs(0)).toBe(15_000);
    expect(VoiceDeadlines.speakingMs(300)).toBeGreaterThan((300 / 12) * 1000);
  });
});
