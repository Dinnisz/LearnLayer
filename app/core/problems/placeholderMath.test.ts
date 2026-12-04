import { describe, expect, it } from "vitest";
import { PlaceholderMath } from "./placeholderMath";

describe("a value the model left out of a formula", () => {
  it("is a «?» in the maths (EO 3.2.9, step 2)", () => {
    expect(PlaceholderMath.inLatex(String.raw`i_1 = \frac{V_1 - (-V_3)}{R_2} = \frac{6 - (-?)}{50}`)).toBe(true);
    expect(
      PlaceholderMath.inPart({ answerLatex: null, cards: [{ title: "", note: null, latex: "x = ?" } as never] }),
    ).toBe(true);
  });

  it("is not a «?» in words, nor a formula without one", () => {
    expect(PlaceholderMath.inLatex(String.raw`\text{Porquê?}\ x = 3`)).toBe(false);
    expect(PlaceholderMath.inLatex(String.raw`V_{AB} = V_2 + V_3 = 9\text{ V}`)).toBe(false);
    expect(PlaceholderMath.inPart({ answerLatex: "x = 1", cards: null })).toBe(false);
  });
});
