import { describe, expect, it } from "vitest";
import {
  assumedBody,
  bodySize,
  cropLayout,
  largestSize,
  questionScale,
  QuestionSplit,
  StageGeometry,
} from "./questionScale";

// A question set in 10 pt body text, 400 pt wide and 200 pt tall on its page, on a 956 pt stage.
const base = { body: 10, fits: 3, height: 200, available: 956 };

describe("questionScale (Stage.init)", () => {
  it("reads at 17 pt, within its width and 45 % of the height", () => {
    expect(questionScale({ ...base, compact: false })).toBeCloseTo(1.7);
    expect(questionScale({ ...base, compact: false, fits: 1.2 })).toBeCloseTo(1.2);
    expect(questionScale({ ...base, compact: false, height: 300 })).toBeCloseTo((956 * 0.45) / 300);
  });

  it("keeps 14 pt past 45 % of the height, in the room the choices or the work leave (Dinis, 2026-12-31)", () => {
    // Over the four choices: 956 − 2·28 − 160 = 740 pt.
    expect(questionScale({ ...base, compact: false, choosing: true, height: 500 })).toBeCloseTo(1.4);
    expect(questionScale({ ...base, compact: false, choosing: true, height: 800 })).toBeCloseTo(740 / 800);
    // Over the hint or the answer's field: 60 %.
    expect(questionScale({ ...base, compact: false, height: 600 })).toBeCloseTo((956 * 0.6) / 600);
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

describe("a typeset question whose lines break differently at each zoom", () => {
  // WebKit, circuit question at 1470 × 956: 451 tall at one zoom, 457 at the other, back and forth for ever.
  const heightAt = (scale: number) => (scale > 0.945 ? 457 : 451);
  const scaleOf = (height: number) => questionScale({ body: 17, compact: false, fits: 2, height, available: 956 });

  it("settles on one size", () => {
    let size = { width: 0, height: 0 };
    const scales: number[] = [];
    for (let frame = 0; frame < 20; frame += 1) {
      size = largestSize(size, { width: 720, height: heightAt(scales.at(-1) ?? 1) });
      scales.push(scaleOf(size.height));
    }
    expect(new Set(scales.slice(2)).size).toBe(1);
    expect(largestSize(size, { width: 720, height: 451 })).toBe(size);
  });
});

describe("a part beside its statement (QuestionSplit)", () => {
  // Geografia A 2026 7.1: 480 pt wide, a short part under a statement with two maps, 11 pt letters.
  const maps = {
    body: 11,
    width: 1272,
    available: 956,
    part: { width: 480, height: 105 },
    context: { width: 480, height: 540 },
    stackedPart: 6.9,
    stackedBody: 6.9,
    stackedHeight: 430,
  };

  it("reads both at 13 pt or more where one column gave 7", () => {
    const split = QuestionSplit.of(maps)!;
    expect(split.part * 11).toBeGreaterThan(13);
    expect(split.context * 11).toBeGreaterThan(13);
    expect(split.left + split.right + QuestionSplit.gap).toBeCloseTo(1272);
    expect(split.context * 540).toBeLessThanOrEqual(956 - StageGeometry.edge(false) - QuestionSplit.foot);
  });

  it("leaves one column that reads well, and a narrow window", () => {
    expect(QuestionSplit.of({ ...maps, stackedPart: 17, stackedBody: 17, stackedHeight: 400 })).toBeNull();
    expect(QuestionSplit.of({ ...maps, width: 700 })).toBeNull();
    // 1024 pt wide: the question's own 17 pt are not given up for the figure's letters.
    expect(QuestionSplit.of({ ...maps, width: 968, stackedPart: 17, stackedBody: 6 })).toBeNull();
  });
});

describe("a part beside its statement under an open solution (QuestionSplit.compact)", () => {
  const open = {
    body: 11,
    width: 1272,
    available: 956,
    part: { width: 480, height: 105 },
    context: { width: 480, height: 540 },
    partScale: 14 / 11,
    stackedPart: 3,
    stackedHeight: 330,
  };

  it("keeps the part at 14 pt and its maps in a third of the height", () => {
    const split = QuestionSplit.compact(open)!;
    expect(split.part * 11).toBeCloseTo(14);
    expect(split.context * 540).toBeLessThanOrEqual(956 * 0.32 + 1e-6);
  });

  it("leaves one column that reads well, and a column with no room beside the part", () => {
    expect(QuestionSplit.compact({ ...open, stackedPart: 14, stackedHeight: 200 })).toBeNull();
    expect(QuestionSplit.compact({ ...open, part: { width: 900, height: 105 } })).toBeNull();
  });
});

describe("the figures of an open solution, out of the steps' way", () => {
  const open = {
    body: 11,
    width: 870,
    available: 956,
    part: { width: 480, height: 105 },
    context: { width: 480, height: 540 },
    partScale: 14 / 11,
    stackedPart: 3,
    stackedHeight: 330,
  };

  it("go under the formulas and the graph, inside the room left there", () => {
    const under = { width: 520, height: 420 };
    const split = QuestionSplit.compact({ ...open, under })!;
    expect(split.under).toBe(true);
    expect(split.context * 540).toBeLessThanOrEqual(420 + 1e-6);
    expect(split.context * 480).toBeLessThanOrEqual(520 + 1e-6);
  });

  it("stay beside the part when a long right column leaves them nothing", () => {
    expect(QuestionSplit.compact({ ...open, under: { width: 520, height: 60 } })?.under).toBeUndefined();
  });

  it("take the empty right column only while the steps keep their width", () => {
    const column = QuestionSplit.besideWork(1272, 956)!;
    expect(column.left).toBeGreaterThan(700);
    expect(column.left + column.width).toBeCloseTo(1272);
    expect(QuestionSplit.besideWork(880, 700)).toBeNull();
  });
});

describe("a small window (QuestionSplit.over)", () => {
  const small = {
    body: 11,
    width: 968,
    available: 700,
    part: { width: 484, height: 80 },
    context: { width: 484, height: 330 },
    stackedPart: 9,
    stackedBody: 9,
    stackedHeight: 380,
  };

  it("puts the choices beside the part and the map under both, larger than two columns", () => {
    const split = QuestionSplit.of({ ...small, choosing: true })!;
    const columns = QuestionSplit.of(small);
    expect(split.over).toBeGreaterThan(0);
    expect(split.over! + QuestionSplit.choicesWidth).toBeLessThanOrEqual(968);
    expect(Math.min(split.part, split.context) * 11).toBeGreaterThan(12);
    expect(Math.min(split.part, split.context)).toBeGreaterThan(Math.min(columns!.part, columns!.context));
  });

  it("leaves a window with room as it was", () => {
    const roomy = { ...small, width: 1272, available: 956, context: { width: 484, height: 420 } };
    expect(QuestionSplit.of({ ...roomy, choosing: true })?.over).toBeUndefined();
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
