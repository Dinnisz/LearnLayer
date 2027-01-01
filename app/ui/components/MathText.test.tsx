// After LearnLayerTests/NoteTextCodeRenderTests.swift @ ref 2026-11-04: an opened step note with a code block renders,
// its program kept line for line in its own block, the prose around it as text.

import { renderToStaticMarkup } from "react-dom/server";
import katex from "katex";
import { describe, expect, it, test } from "vitest";
import { latexToUnicode } from "@core/math/latexText";
import { displayCases, fitScale, MathText, readyForKatex, smallestFit, typeset, typesetError } from "./Math";

describe("MathText with code", () => {
  test("an opened note with code renders, with the program kept line for line", () => {
    const note = "Percorre-se a lista:\n```python\ndef soma(xs):\n    return sum(xs)\n```\nE devolve-se o total.";
    const html = renderToStaticMarkup(<MathText text={note} />);
    expect(html).toContain('class="code-block"');
    expect(html).toContain("Percorre-se a lista:");
    expect(html).toContain("E devolve-se o total.");
    // The keyword in Dark+ blue, the indentation kept.
    expect(html).toContain('<span style="color:#569CD6">def</span>');
    expect(html.replace(/<[^>]+>/g, "")).toContain("def soma(xs):\n    return sum(xs)");
  });

  test("text without code stays as it was", () => {
    const html = renderToStaticMarkup(<MathText text="f(x) = 2x + 1\nf(3) = 7" />);
    expect(html).not.toContain("code-block");
  });
});

describe("a displayed formula wider than its column (Mac report I10)", () => {
  test("is set smaller to fit, down to a floor past which it scrolls", () => {
    expect(fitScale(400, 500)).toBe(1);
    expect(fitScale(500, 400)).toBeCloseTo(0.8);
    expect(fitScale(1000, 400)).toBe(smallestFit);
    expect(fitScale(0, 400)).toBe(1);
  });
});

describe("a displayed piecewise formula", () => {
  it("is set with its fractions full size", () => {
    const piecewise = String.raw`f(x)=\begin{cases} \frac{e^{x-3}-1}{x^2-9} & \text{se } x>3 \\ 4 & \text{se } x \le 3 \end{cases}`;
    expect(displayCases(piecewise)).toContain(String.raw`\begin{dcases}`);
    expect(displayCases(piecewise)).toContain(String.raw`\end{dcases}`);
    const shown = typeset(piecewise, true);
    expect(shown).not.toBeNull();
    // Not what `cases` gives: there the fraction's parts are set a size smaller (text style).
    const small = katex.renderToString(piecewise, { displayMode: true, throwOnError: true });
    expect(shown).not.toBe(small);
  });
});

describe("why a formula can't be drawn", () => {
  it("says KaTeX's reason without the formula, and nothing when it can be drawn", () => {
    expect(typesetError(String.raw`\frac{1}{2}`)).toBeNull();
    const why = typesetError("$f(x) = 1$");
    expect(why).not.toBeNull();
    expect(why).not.toContain("f(x)");
    expect(why!.length).toBeLessThanOrEqual(80);
  });
});

describe("a sign table in a step", () => {
  it("is drawn as a table, its cells cleaned up as any formula", () => {
    const table = String.raw`\begin{array}{c|ccccc} x & -\infty & & -1 & & +\infty \\ \hline f' & & + & 0 & - & \\ f & & \nearrow & \text{máx.} & \searrow & \end{array}`;
    expect(typesetError(table)).toBeNull();
    expect(typeset(table, true)).toContain("vlist");
    expect(readyForKatex(table)).toContain(String.raw`\begin{array}{c|ccccc}`);
    expect(readyForKatex(table)).toContain(String.raw`\hline`);
    expect(readyForKatex(String.raw`x \geqslant 1`)).not.toContain("geqslant");
  });
});

describe("the euro sign", () => {
  test("a formula with \\euro in it is typeset, not set as plain text", () => {
    expect(typesetError("Q_d(P) = Q_s \\implies Q_d(P) = 10 \\implies P = 160\\text{ \\euro}")).toBeNull();
    expect(typesetError("160\\text{ \\euro}", false)).toBeNull();
    expect(latexToUnicode("160\\text{ \\euro}")).toBe("160 €");
  });
});
