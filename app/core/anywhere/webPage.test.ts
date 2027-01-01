// What a click reads on a web page. `fixtures/web-pages/readings.json` holds the pieces Safari's engine gave for each page
// there (`fixtures/web-pages/README.md` says how to read them again) and where each click fell.

import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { pageRegion } from "./clickReading";
import { screenQuestionFromUIA } from "./uiaQuestion";
import { mathLine, questionInPage, type WebPage } from "./webPage";

interface Recorded {
  page: WebPage;
  clicks: { on: string; point: { x: number; y: number }; has: string[]; hasNot: string[] }[];
}
const recorded = JSON.parse(
  readFileSync(new URL("../../../fixtures/web-pages/readings.json", import.meta.url), "utf8"),
) as Record<string, Recorded>;

// The same pages in Chrome, where it gives them differently: a formula's letters in the mathematical alphabet, what is
// scrolled out of the window flattened on its edge, a compulsory question's star in a box of its own (2027-01-01).
const inChrome = JSON.parse(
  readFileSync(new URL("../../../fixtures/web-pages/readings-chrome.json", import.meta.url), "utf8"),
) as Record<string, Recorded>;

describe("a web page's question in Chrome", () => {
  for (const [name, { page, clicks }] of Object.entries(inChrome))
    for (const click of clicks)
      it(`${name}: a click on ${click.on} reads that question, whole and alone`, () => {
        const text = questionInPage(page, click.point)?.text ?? "";
        for (const words of click.has) expect(text).toContain(words);
        for (const words of click.hasNot) expect(text).not.toContain(words);
      });

  it("keeps a formula in its sentence, and an option's letter with its words", () => {
    const { page, clicks } = inChrome.quiz!;
    expect(questionInPage(page, clicks[0]!.point)?.text).toBe(
      "Pergunta 1\nDetermine uma solução particular não nula da equação y‴ + 2y″ + 10y′ = 0.",
    );
    const moodle = inChrome["h-moodle"]!;
    expect(questionInPage(moodle.page, moodle.clicks[0]!.point)?.text).toContain("a. 1,0 A\nb. 2,0 A\nc. 2,4 A");
  });
});

describe("a web page's question", () => {
  for (const [name, { page, clicks }] of Object.entries(recorded))
    for (const click of clicks)
      it(`${name}: a click on ${click.on} reads that question, whole and alone`, () => {
        const text = questionInPage(page, click.point)?.text ?? "";
        for (const words of click.has) expect(text).toContain(words);
        for (const words of click.hasNot) expect(text).not.toContain(words);
      });

  it("keeps each line of an exercise apart, with its formula whole", () => {
    const { page, clicks } = recorded.sheet!;
    expect(questionInPage(page, clicks[1]!.point)?.text).toBe("Exercise 1\nSolve the equation.\n2x + 6 = 14");
  });

  it("never reads what the student typed in an answer's field", () => {
    const { page, clicks } = recorded["h-moodle"]!;
    expect(JSON.stringify(page)).not.toContain("rascunho");
    expect(questionInPage(page, clicks[2]!.point)?.text).toBe(
      "Pergunta 2\nExplique a diferença entre força eletromotriz e diferença de potencial.",
    );
  });

  it("comes before the block's single line", () => {
    const { page, clicks } = recorded.sheet!;
    const node = { text: "Exercise 1 Solve the equation. Exercise 2 Solve the equation.", kind: "group" as const };
    const frame = { x: 0, y: 0, width: 800, height: 500 };
    const block = { index: 0, nodes: [{ ...node, frame, hasImage: false }] };
    const found = screenQuestionFromUIA({ longText: null, block, page, focus: "" }, "Safari", clicks[1]!.point);
    expect(found?.method).toBe("page");
    expect(found?.text).not.toContain("Exercise 2");
  });

  it("gives nothing far from any text", () => {
    expect(questionInPage(recorded.sheet!.page, { x: 90_000, y: 90_000 })).toBeNull();
  });
});

describe("a formula in a line", () => {
  const sym = (text: string, kind = "Identifier") => ({ kind, children: [{ text }] });
  it("brackets a fraction's parts only when they need it", () => {
    const sum = { kind: "Row", children: [sym("x"), sym("+", "Operator"), sym("1", "Number")] };
    expect(mathLine({ kind: "Fraction", parts: { numerator: sym("x"), denominator: sum } })).toBe("x/(x + 1)");
  });
  it("writes a sign in front without a space", () => {
    expect(mathLine({ kind: "Row", children: [sym("−", "Operator"), sym("x")] })).toBe("−x");
  });
});

describe("a web question's picture", () => {
  const window = { frame: { x: 0, y: 0, width: 1000, height: 800 }, lines: [] };
  const found = {
    text: "What is the SI unit of force?",
    frame: { x: 100, y: 100, width: 400, height: 120 },
    appName: "Safari",
    bundleID: null,
    hasImage: false,
    method: "page",
    focus: "",
    textFrames: [{ x: 110, y: 110, width: 200, height: 20 }],
  };
  const region = (box: { x: number; y: number; width: number; height: number }) => ({
    frame: { x: 100, y: 100, width: 400, height: 200 },
    label: null,
    part: null,
    displayFrame: null,
    hasFigure: true,
    cut: false,
    text: "",
    crops: [{ x: 100, y: 100, width: 400, height: 200 }],
    figureBoxes: [box],
    lines: [],
  });
  it("takes the card around the words for no drawing, and a drawing under them for one", () => {
    expect(pageRegion(found, region({ x: 0, y: 0, width: 1, height: 1 }), window).hasFigure).toBe(false);
    expect(pageRegion(found, region({ x: 0.1, y: 0.4, width: 0.5, height: 0.5 }), window).hasFigure).toBe(true);
  });
});
