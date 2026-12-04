import { describe, expect, it } from "vitest";
import { citedLines, inRanges } from "./citedLines";

describe("the lines a reading question cites (review of 2026-11-23, P9)", () => {
  it("are read in Portuguese and English", () => {
    expect(citedLines("Explique o sentido das expressões citadas (linhas 27 a 38).")).toEqual([{ from: 27, to: 38 }]);
    expect(citedLines("Nas linhas 11-16 e 23-27, o narrador…")).toEqual([
      { from: 11, to: 16 },
      { from: 23, to: 27 },
    ]);
    expect(citedLines("a expressão «em suma» (l. 12)")).toEqual([{ from: 12, to: 12 }]);
    expect(citedLines("nos versos 5 a 8")).toEqual([{ from: 5, to: 8 }]);
    expect(citedLines("In lines 3-5, the writer…")).toEqual([{ from: 3, to: 5 }]);
  });

  it("are none when no line is named", () => {
    expect(citedLines("Explique a ideia central do texto.")).toEqual([]);
    expect(citedLines("2.1. Calcule f(3).")).toEqual([]);
  });

  it("hold a line", () => {
    expect(inRanges(30, [{ from: 27, to: 38 }])).toBe(true);
    expect(inRanges(39, [{ from: 27, to: 38 }])).toBe(false);
  });
});
