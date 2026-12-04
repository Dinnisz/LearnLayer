import { describe, expect, it } from "vitest";
import { MarkerSweep } from "./markerSweep";

describe("the marker's sweep over a text answer's quotes (EvidenceAnswerView.swift 79–107)", () => {
  it("runs at reading pace, between 0.6 and 1.6 s a quote", () => {
    expect(MarkerSweep.duration(10)).toBe(0.6);
    expect(MarkerSweep.duration(50)).toBeCloseTo(0.9);
    expect(MarkerSweep.duration(500)).toBe(1.6);
  });

  it("starts after 0.4 s and leaves each quote its run, a pause and its point's flight", () => {
    const [first, second] = MarkerSweep.timings([50, 10]);
    expect(first).toEqual({ start: 0.4, duration: expect.closeTo(0.9) as unknown as number });
    expect(second!.start).toBeCloseTo(0.4 + 0.9 + 0.25 + 0.55);
  });

  it("marks a quote broken over lines one line after the other", () => {
    const whole = { start: 1, duration: 1 };
    expect(MarkerSweep.piece(whole, 100, 0, 40)).toEqual({ start: 1, duration: 0.4 });
    const second = MarkerSweep.piece(whole, 100, 40, 60);
    expect(second.start).toBeCloseTo(1.4);
    expect(second.duration).toBeCloseTo(0.6);
  });
});
