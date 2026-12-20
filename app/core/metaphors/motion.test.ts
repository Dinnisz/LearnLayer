import { it, expect } from "vitest";
import { easeInOut, easeOut, spring, stagger, phase, speechClock, keyframes } from "./motion";
it("samples bounded monotone curves without history", () => {
  for (const curve of [easeInOut, easeOut, spring]) {
    expect(curve(0)).toBe(0);
    expect(curve(1)).toBe(1);
    for (let i = 100; i > 0; i--) expect(curve(i / 100)).toBeGreaterThanOrEqual(curve((i - 1) / 100));
  }
  expect(phase(0.5, 0.4, 0.6)).toBeCloseTo(0.5);
  expect(stagger(0, 3, 0.25)).toBeGreaterThan(stagger(2, 3, 0.25));
});
it("settles within short lines and dissolves for 200 ms", () => {
  expect(speechClock(0.05, 3).u).toBeCloseTo(0);
  expect(speechClock(0.9, 3).u).toBeCloseTo(1);
  expect(speechClock(1, 0.15).u).toBe(1);
  expect(keyframes(0.45, 2, [0, 0.5, 1]).mix).toBeCloseTo(0.5);
});
