// MatA 2026 12 answered «1,439 %» over its own equation, whose root is 1,375 %, and was shown as confirmed (live test
// 2026-11-25).

import { describe, expect, it } from "vitest";
import { EquationRoot } from "./equationRoot";
import { decodeProblemSolution } from "./problemSolution";

const part = (value: string) =>
  decodeProblemSolution({
    subject: "Matemática A",
    parts: [
      {
        label: "12.",
        asks: "a",
        hint: "h",
        steps: [],
        answer: { text: `${value.replace(".", ",")}%`, expression: value },
        cards: [
          { title: "Capital", note: null, latex: String.raw`C = 12\,500 \times (1 + 0{,}20) = 15\,000\text{ euros}` },
          {
            title: "Equação",
            note: null,
            latex: String.raw`500\left(1+\frac{100}{j}\right)\left(\left(1+\frac{j}{100}\right)^{25}-1\right) = 15\,000`,
          },
          { title: "Resposta", note: null, latex: String.raw`j \approx ${value.replace(".", "{,}")}\%` },
        ],
      },
    ],
  }).parts[0]!;

describe("the answer put back into its own equation", () => {
  it("finds a value that does not solve it", () => {
    expect(EquationRoot.slip(part("1.439"))).toContain("j = 1.439");
    expect(EquationRoot.slip(part("1.429"))).not.toBeNull();
  });

  it("lets the right value through, rounded as the item asks", () => {
    expect(EquationRoot.slip(part("1.375"))).toBeNull();
  });

  it("says nothing with no equation in the answer's variable", () => {
    const none = decodeProblemSolution({
      subject: "Matemática A",
      parts: [
        {
          label: "1",
          asks: "a",
          hint: "h",
          steps: [],
          answer: { text: "x = 2", expression: "2" },
          cards: [{ title: "t", note: null, latex: String.raw`y^2 = 9` }],
        },
      ],
    }).parts[0]!;
    expect(EquationRoot.slip(none)).toBeNull();
  });
});
