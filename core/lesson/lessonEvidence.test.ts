// Port of onALegibleQuestionQuotedWordsAreColouredAndOnlyValuesOrFiguresRinged and
// aSingleValueIsANumberWithItsUnitOrAShortSymbolNotWords (LearnLayerTests/MascotLessonTests.swift @ ref 2026-11-04).

import { describe, expect, it } from "vitest";
import { LessonEvidence } from "./lessonEvidence";

const mark = (op: string, quote: string | null, note: string | null = null, onFigure = false) => ({
  op,
  quote,
  note,
  onFigure,
});

describe("how a part of the question is marked where it stands", () => {
  it("on a legible question quoted words are coloured, and only values or figures ringed", () => {
    const run = "1000 € a 5% ao ano";
    // Words: tinted whichever verb the lesson used; never ringed or underlined.
    for (const op of ["zoom", "underline", "circle"]) {
      expect(LessonEvidence.inPlaceOp(mark(op, run), true)).toBe("tint");
      expect(LessonEvidence.inPlaceOp(mark(op, "local maxima and minima"), true)).toBe("tint");
    }
    // A lone value on a clear question: its letters coloured, not ringed (fewer rings). A part of a figure: ringed.
    for (const value of ["5%", "1000 €", "3 mA", "x", "R2", "f(x)", "x³"]) {
      expect(LessonEvidence.inPlaceOp(mark("zoom", value), true), value).toBe("tint");
      expect(LessonEvidence.inPlaceOp(mark("circle", value), true), value).toBe("tint");
    }
    expect(LessonEvidence.inPlaceOp(mark("zoom", null, null, true), true)).toBe("circle");
    // A label printed in a figure is letters: coloured, not ringed (Dinis, 2026-11-22); ringed when it can't be read.
    expect(LessonEvidence.inPlaceOp(mark("circle", "R1", null, true), true)).toBe("tint");
    expect(LessonEvidence.inPlaceOp(mark("circle", "R1", null, true), false)).toBe("circle");
    // A ring with a note keeps its ring: the note is drawn from it.
    // Legible, a value with a note is coloured, its note beside it (Dinis, 2026-11-24: colour, not rings).
    expect(LessonEvidence.inPlaceOp(mark("circle", "5%", "the rate"), true)).toBe("tint");
    expect(LessonEvidence.inPlaceOp(mark("circle", "5%", "the rate"), false)).toBe("circle");
    // Round a run of words it ran over the options under it (review of 2026-11-23, B24): coloured, the note beside.
    expect(
      LessonEvidence.inPlaceOp(mark("circle", "lendo os quatro policiais seguidos", "condição de leitura"), true),
    ).toBe("tint");
    expect(
      LessonEvidence.inPlaceOp(mark("circle", "lendo os quatro policiais seguidos", "condição de leitura"), false),
    ).toBe("underline");
    // A box the model ringed stays ringed; one it enlarged on words is coloured.
    expect(LessonEvidence.inPlaceOp(mark("circle", null), true)).toBe("circle");
    expect(LessonEvidence.inPlaceOp(mark("zoom", null), true)).toBe("tint");
    // Too small to read: words are underlined in place, a run of them is never ringed.
    expect(LessonEvidence.inPlaceOp(mark("circle", run), false)).toBe("underline");
    expect(LessonEvidence.inPlaceOp(mark("zoom", "5%"), false)).toBe("circle");
    // Other verbs are kept.
    for (const op of ["highlight", "crossOut", "arrow", "point"])
      expect(LessonEvidence.inPlaceOp(mark(op, run), true)).toBe(op);
  });

  it("colours words and expressions on the group's statement, not a ring round them (Mac report D, point 8)", () => {
    const statement = (op: string, quote: string | null) => ({ ...mark(op, quote), onStatement: true });
    expect(LessonEvidence.inPlaceOp(statement("circle", "y = x² e x = 0"), true)).toBe("tint");
    expect(LessonEvidence.inPlaceOp(statement("circle", "cos(2π/3) exato"), true)).toBe("tint");
    // A lone value keeps the model's verb, and a statement too small to read too.
    // A lone value on the statement is coloured too (Dinis, 2026-11-24).
    expect(LessonEvidence.inPlaceOp(statement("circle", "5%"), true)).toBe("tint");
    expect(LessonEvidence.inPlaceOp(statement("circle", "y = x² e x = 0"), false)).toBe("circle");
    expect(LessonEvidence.inPlaceOp(statement("highlight", "y = x² e x = 0"), true)).toBe("highlight");
  });

  it("a single value is a number with its unit or a short symbol, not words", () => {
    for (const value of ["5%", "1000 €", "3 mA", "12 V", "x", "R2", "f(x)", "x³", "Δt"])
      expect(LessonEvidence.isSingleValue(value), value).toBe(true);
    for (const words of ["1000 € a 5% ao ano", "local", "second derivative", "x³ −− 3x² −− 9x ++", "", "   "])
      expect(LessonEvidence.isSingleValue(words), words).toBe(false);
  });
});
