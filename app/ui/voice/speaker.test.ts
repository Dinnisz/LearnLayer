// The mascot is heard again after the Mac's audio output changes (Dinis, 2026-12-07: no voice after opening OBS): a
// context that does not wake, or whose clock stands still, is replaced, and the line is played by an audio element.

import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

type Behaviour = { wakes: boolean; clockRuns: boolean };

let behaviours: Behaviour[] = [];
let contexts: FakeContext[] = [];
let elementsPlayed = 0;

class FakeSource {
  buffer: unknown = null;
  private ended: (() => void) | null = null;
  constructor(private readonly owner: FakeContext) {}
  connect() {}
  disconnect() {}
  addEventListener(name: string, listener: () => void) {
    if (name === "ended") this.ended = listener;
  }
  start() {
    this.owner.started += 1;
    if (this.owner.behaviour.clockRuns) setTimeout(() => this.ended?.(), 100);
  }
  stop() {}
}

class FakeContext {
  state: string = "suspended";
  started = 0;
  closed = false;
  readonly behaviour: Behaviour;
  private readonly born = Date.now();
  constructor() {
    this.behaviour = behaviours.shift() ?? { wakes: true, clockRuns: true };
    contexts.push(this);
  }
  get currentTime() {
    return this.behaviour.clockRuns ? (Date.now() - this.born) / 1000 : 0;
  }
  get destination() {
    return {};
  }
  resume() {
    if (this.behaviour.wakes) {
      this.state = "running";
      return Promise.resolve();
    }
    return new Promise<void>(() => {});
  }
  close() {
    this.closed = true;
    this.state = "closed";
    return Promise.resolve();
  }
  decodeAudioData() {
    return Promise.resolve({ duration: 0.1 });
  }
  createBufferSource() {
    return new FakeSource(this);
  }
  createAnalyser() {
    return { fftSize: 0, connect() {}, disconnect() {}, getByteTimeDomainData() {} };
  }
}

class FakeAudioElement {
  currentTime = 0;
  duration = 0.1;
  private ended: (() => void) | null = null;
  addEventListener(name: string, listener: () => void) {
    if (name === "ended") this.ended = listener;
  }
  play() {
    elementsPlayed += 1;
    setTimeout(() => this.ended?.(), 50);
    return Promise.resolve();
  }
  pause() {}
}

beforeEach(() => {
  behaviours = [];
  contexts = [];
  elementsPlayed = 0;
  vi.resetModules();
  vi.stubGlobal("window", globalThis);
  vi.stubGlobal("AudioContext", FakeContext);
  vi.stubGlobal("Audio", FakeAudioElement);
  vi.stubGlobal("requestAnimationFrame", () => 0);
  vi.stubGlobal("cancelAnimationFrame", () => {});
  URL.createObjectURL = () => "blob:line";
  URL.revokeObjectURL = () => {};
});

afterEach(() => {
  vi.unstubAllGlobals();
});

async function play() {
  const { playAudio } = await import("./speaker");
  return playAudio(new Uint8Array([1, 2, 3]), () => {}, undefined);
}

describe("playAudio", () => {
  it("plays on the audio context when it wakes and its clock runs", async () => {
    expect(await play()).toBe(true);
    expect(contexts).toHaveLength(1);
    expect(contexts[0]!.started).toBe(1);
    expect(elementsPlayed).toBe(0);
  });

  it("makes a new context when the old one never wakes", async () => {
    behaviours = [
      { wakes: false, clockRuns: false },
      { wakes: true, clockRuns: true },
    ];
    expect(await play()).toBe(true);
    expect(contexts).toHaveLength(2);
    expect(contexts[0]!.closed).toBe(true);
    expect(contexts[1]!.started).toBe(1);
  });

  it("plays the line with an audio element when no context wakes", async () => {
    behaviours = [
      { wakes: false, clockRuns: false },
      { wakes: false, clockRuns: false },
    ];
    expect(await play()).toBe(true);
    expect(elementsPlayed).toBe(1);
  });

  it("says the line again with an audio element when the context's clock stands still, and lets that context go", async () => {
    behaviours = [
      { wakes: true, clockRuns: false },
      { wakes: true, clockRuns: true },
    ];
    expect(await play()).toBe(true);
    expect(elementsPlayed).toBe(1);
    expect(contexts[0]!.closed).toBe(true);
    // The next line plays on a new context.
    const { playAudio } = await import("./speaker");
    expect(await playAudio(new Uint8Array([1]), () => {}, undefined)).toBe(true);
    expect(contexts).toHaveLength(2);
    expect(contexts[1]!.started).toBe(1);
  });

  it("makes a new context on a click when the one it has is not running, and keeps one that runs", async () => {
    behaviours = [
      { wakes: false, clockRuns: false },
      { wakes: true, clockRuns: true },
    ];
    const { unlockAudio } = await import("./speaker");
    unlockAudio();
    expect(contexts).toHaveLength(1);
    unlockAudio();
    expect(contexts).toHaveLength(2);
    expect(contexts[0]!.closed).toBe(true);
    unlockAudio();
    expect(contexts).toHaveLength(2);
  });
});
