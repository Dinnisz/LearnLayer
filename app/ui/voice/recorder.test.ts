// The microphone request in the introduction never leaves the screen waiting (launch report I1).

import { afterEach, describe, expect, it, vi } from "vitest";
import { Recorder } from "./recorder";

// The page's audio context: here it never wakes, as on the Mac when the talk key is pressed in another app.
vi.mock("./speaker", () => ({ borrowAudio: vi.fn(async () => null), returnAudio: vi.fn() }));

function fakeStream() {
  const track = { stop: vi.fn() };
  return { stream: { getTracks: () => [track] } as unknown as MediaStream, track };
}

function stubMicrophone(request: () => Promise<MediaStream>) {
  vi.stubGlobal("window", globalThis);
  vi.stubGlobal("navigator", { mediaDevices: { getUserMedia: vi.fn(request) } });
}

afterEach(() => {
  vi.unstubAllGlobals();
  vi.useRealTimers();
});

describe("Recorder.start", () => {
  it("gives up after the timeout when the system never answers, and lets go of a late microphone", async () => {
    vi.useFakeTimers();
    const { stream, track } = fakeStream();
    let answer: (value: MediaStream) => void = () => {};
    stubMicrophone(() => new Promise((resolve) => (answer = resolve)));
    const recorder = new Recorder();
    const started = recorder.start(undefined, { timeoutMs: 8000 });
    await vi.advanceTimersByTimeAsync(8000);
    await expect(started).resolves.toBe(false);
    expect(recorder.failure).toBe("timeout");
    answer(stream);
    await vi.runAllTimersAsync();
    expect(track.stop).toHaveBeenCalled();
  });

  it("says unavailable when the microphone is refused", async () => {
    stubMicrophone(() => Promise.reject(new Error("NotAllowedError")));
    const recorder = new Recorder();
    await expect(recorder.start(undefined, { timeoutMs: 8000 })).resolves.toBe(false);
    expect(recorder.failure).toBe("unavailable");
  });

  it("does not keep the microphone on when the screen stopped it while the request was pending", async () => {
    const { stream, track } = fakeStream();
    let answer: (value: MediaStream) => void = () => {};
    stubMicrophone(() => new Promise((resolve) => (answer = resolve)));
    const recorder = new Recorder();
    const started = recorder.start();
    await recorder.stop();
    answer(stream);
    await expect(started).resolves.toBe(false);
    expect(track.stop).toHaveBeenCalled();
  });

  it("says unavailable where there are no media devices", async () => {
    vi.stubGlobal("window", globalThis);
    vi.stubGlobal("navigator", {});
    const recorder = new Recorder();
    await expect(recorder.start()).resolves.toBe(false);
    expect(recorder.failure).toBe("unavailable");
  });

  it("says asleep and lets go of the microphone when the page's audio will not wake", async () => {
    const { stream, track } = fakeStream();
    stubMicrophone(() => Promise.resolve(stream));
    const recorder = new Recorder();
    await expect(recorder.start()).resolves.toBe(false);
    expect(recorder.failure).toBe("asleep");
    expect(track.stop).toHaveBeenCalled();
  });
});
