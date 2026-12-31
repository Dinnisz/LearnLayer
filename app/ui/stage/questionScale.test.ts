import { describe, expect, it } from "vitest";
import { assumedBody, bodySize, cropLayout, questionScale } from "./questionScale";

// A question set in 10 pt body text, 400 pt wide and 200 pt tall on its page, on a 956 pt stage.
const base = { body: 10, fits: 3, height: 200, available: 956 };

describe("questionScale (Stage.init)", () => {
  it("reads at 17 pt, within its width and 45 % of the height", () => {
    expect(questionScale({ ...base, compact: false })).toBeCloseTo(1.7);
    expect(questionScale({ ...base, compact: false, fits: 1.2 })).toBeCloseTo(1.2);
    expect(questionScale({ ...base, compact: false, height: 600 })).toBeCloseTo((956 * 0.45) / 600);
  });

  it("drops to 14 pt and 30 % once the solution is open", () => {
    expect(questionScale({ ...base, compact: true })).toBeCloseTo(1.4);
    expect(questionScale({ ...base, compact: true, height: 250 })).toBeCloseTo((956 * 0.3) / 250);
  });

  it("stays readable when 30 % would set it under 11 pt (review of 2026-11-23, B5)", () => {
    // 30 % gives 9.6 pt; 11 pt takes 330 of 956, under 35 %: 11 pt.
    expect(questionScale({ ...base, compact: true, height: 300 })).toBeCloseTo(1.1);
    // So tall that 11 pt would pass 35 % of the height: 35 %.
    expect(questionScale({ ...base, compact: true, height: 1000 })).toBeCloseTo((956 * 0.35) / 1000);
  });

  it("keeps 14 pt while the work fits under it", () => {
    expect(questionScale({ ...base, compact: true, panel: 500 })).toBeCloseTo(1.4);
  });

  it("gives up only the room the work needs", () => {
    // 956 − 2·28 − 16 − 650 = 234 pt for a question 200 tall: 11.7 pt.
    expect(questionScale({ ...base, compact: true, panel: 650 })).toBeCloseTo(234 / 200);
  });

  it("never goes below 11 pt", () => {
    expect(questionScale({ ...base, compact: true, panel: 900 })).toBeCloseTo(1.1);
  });

  it("is never made larger by the floor when it was already smaller", () => {
    // Too wide for 11 pt already: the floor is the width's scale.
    expect(questionScale({ ...base, compact: true, fits: 0.8, panel: 900 })).toBeCloseTo(0.8);
  });

  it("uses the compact window's margins", () => {
    // 400 − 2·12 − 8 − 300 = 68 pt for a question 100 tall; 11 pt with a 20 pt body is 0.55.
    const scale = questionScale({
      body: 20,
      fits: 3,
      height: 100,
      available: 400,
      compact: true,
      panel: 300,
      compactWindow: true,
    });
    expect(scale).toBeCloseTo(0.68);
  });
});

describe("the lifted crops", () => {
  it("keep a part's indent under its statement (review of 2026-11-23)", () => {
    const layout = cropLayout([
      { x: 54, width: 460 },
      { x: 84, width: 430 },
    ]);
    expect(layout.indents).toEqual([0, 30]);
    expect(layout.span).toBe(460);
  });
});

describe("the body text's size in a picture of the screen", () => {
  const line = (text: string, height: number) => ({ text, rect: { height } });
  const prose = "The line graph shows the estimated number of";

  it("follows the page's zoom, so the question always reads at 17 pt", () => {
    // SAT 11 at two zooms: its lines were read 15 and 19.7 pt tall.
    for (const height of [15, 19.7, 33.5]) {
      const body = bodySize([line(prose, height), line(prose, height), line(prose, height)]);
      const scale = questionScale({ body, compact: false, fits: 3, height: 100, available: 956 });
      expect(scale * (height / 1.17)).toBeCloseTo(17);
    }
  });

  it("is the prose's, not a fraction's or an option's", () => {
    expect(bodySize([line("2", 9), line("d.x.", 40), line(prose, 23.4), line("A) 7x6", 12)])).toBeCloseTo(20);
    expect(bodySize([line("2", 11.7), line("4 - e2x", 23.4), line("d.x.", 23.4)])).toBeCloseTo(20);
  });

  it("is the assumed one when nothing was read", () => {
    expect(bodySize([])).toBe(assumedBody);
  });
});
