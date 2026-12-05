import { describe, expect, it } from "vitest";
import { SpeechCheck, speechFloor } from "./speechCheck";

const chunk = 4096 / 48000;

describe("SpeechCheck", () => {
  it("does not hear silence while the keys are held", () => {
    const check = new SpeechCheck();
    for (let index = 0; index < 40; index += 1) check.add(0.01, chunk, true);
    expect(check.heard).toBe(false);
  });

  it("hears a short hi", () => {
    const check = new SpeechCheck();
    for (let index = 0; index < 10; index += 1) check.add(0.01, chunk, false);
    for (const level of [0.02, 0.3, 0.45, 0.25, 0.03]) check.add(level, chunk, true);
    expect(check.heard).toBe(true);
  });

  it("does not take one click or bump for a word", () => {
    const check = new SpeechCheck();
    for (const level of [0.02, 0.9, 0.02, 0.02]) check.add(level, chunk, true);
    expect(check.heard).toBe(false);
  });

  it("needs a voice above a noisy room's noise", () => {
    const check = new SpeechCheck();
    for (let index = 0; index < 20; index += 1) check.add(0.12, chunk, false);
    expect(check.threshold).toBeGreaterThan(0.12 * 2);
    for (let index = 0; index < 10; index += 1) check.add(0.15, chunk, true);
    expect(check.heard).toBe(false);
    for (let index = 0; index < 4; index += 1) check.add(0.5, chunk, true);
    expect(check.heard).toBe(true);
  });

  it("starts again from zero when the keys go down again, and ignores bad readings", () => {
    const check = new SpeechCheck();
    for (let index = 0; index < 4; index += 1) check.add(0.5, chunk, true);
    expect(check.heard).toBe(true);
    check.reset();
    expect(check.heard).toBe(false);
    check.add(Number.NaN, chunk, true);
    check.add(0.5, -1, true);
    expect(check.heard).toBe(false);
    expect(check.threshold).toBe(speechFloor);
  });
});
