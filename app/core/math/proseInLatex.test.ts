import { describe, expect, it } from "vitest";
import { signAfterWords, uprightProse } from "./proseInLatex";

describe("words of a sentence inside LaTeX", () => {
  it("sets a sentence's words upright and keeps its maths italic", () => {
    expect(uprightProse("A função f não é contínua em x = 3")).toBe(
      String.raw`\text{A função } f \text{ não é contínua em } x = 3`,
    );
    expect(uprightProse(String.raw`f\ \text{is}\ continuous\ at\ x=3`)).toBe(
      String.raw`f\ \text{is}\ \text{ continuous at }\ x=3`,
    );
  });

  it("leaves maths alone: products of letters, function names, units and fonts", () => {
    for (const latex of [
      "ab = 2",
      String.raw`\lim_{x \to 3^+} f(x) = \frac{1}{6}`,
      String.raw`\sin x + \cos x`,
      "xyz = 1",
      String.raw`\mathrm{km} + \text{metros}`,
      String.raw`\mathbb{R} \setminus \{0\}`,
      "A = (1, 2)",
      "sen x = 1",
    ])
      expect(uprightProse(latex)).toBe(latex);
  });
});

describe("an environment's name", () => {
  it("is left as it is, so the environment can be drawn", () => {
    const aligned = String.raw`\begin{aligned} &\text{a. } i_1 = 60\text{ mA} \\ &\text{b. } V_{AB} = 9\text{ V} \end{aligned}`;
    expect(uprightProse(aligned)).toBe(aligned);
    const table = String.raw`\begin{array}{c|cccc} x & 0 & & 2 \end{array}`;
    expect(uprightProse(table)).toBe(table);
  });
});

describe("a minus straight after words", () => {
  it("is the sign of the number after it, not a subtraction", () => {
    expect(signAfterWords(String.raw`\text{(C) } -3\text{, sendo o } \text{N}_2`)).toBe(
      String.raw`\text{(C) } {-}3\text{, sendo o } \text{N}_2`,
    );
    expect(signAfterWords(String.raw`\text{vale } -\frac{1}{2}`)).toBe(String.raw`\text{vale } {-}\frac{1}{2}`);
  });

  it("leaves a subtraction between values alone", () => {
    for (const latex of [String.raw`x - 3`, String.raw`\text{área} - x`, String.raw`3\text{ m} - 2\text{ m}`])
      expect(signAfterWords(latex), latex).toBe(latex);
  });
});
