import { describe, expect, it } from "vitest";
import { ValueAgreement } from "./valueAgreement";

const step = String.raw`g(-1) = 4 - e^{4}\cdot 0 - \frac{1}{2} - 1 = \frac{5}{2} > 0`;

describe("a value the answer states against its steps", () => {
  it("reads what a step works out", () => {
    expect([...ValueAgreement.computed(step)]).toEqual([["g(-1)", 2.5]]);
    expect([...ValueAgreement.computed(String.raw`f'(2) = 3 \cdot 2^2 = 12`)]).toEqual([["f'(2)", 12]]);
    expect(ValueAgreement.computed(String.raw`g(x) = f(x) + x`).size).toBe(0);
  });

  it("reads what an answer states, and not a value that goes on", () => {
    expect([...ValueAgreement.stated("como g(−1) = 7/2 > 0 e g(0) = 4 − e³ < 0")]).toEqual([["g(-1)", 3.5]]);
    expect([...ValueAgreement.stated(String.raw`$g(-1) = \frac{7}{2}$`)]).toEqual([["g(-1)", 3.5]]);
    expect([...ValueAgreement.stated("f(1) = 2,5 e f(2) = 3")]).toEqual([
      ["f(1)", 2.5],
      ["f(2)", 3],
    ]);
  });

  it("finds the answer that says another value than its step (Mac report 2026-11-23, C2)", () => {
    expect(ValueAgreement.disagreement([step], ["como g(−1) = 7/2 > 0 e g(0) = 4 − e³ < 0"])).toBe("g(-1): 3.5 ≠ 2.5");
    expect(ValueAgreement.disagreement([step], ["como g(−1) = 5/2 > 0"])).toBeNull();
    expect(ValueAgreement.disagreement([step], ["g(−1) ≈ 2,5"])).toBeNull();
    expect(ValueAgreement.disagreement([step], ["f(−1) = 7/2"])).toBeNull();
  });
});

describe("the values in a step's sentence and an aligned chain", () => {
  it("are read as well", () => {
    expect([
      ...ValueAgreement.computed("Calculam-se os valores nos extremos: g(-1) = 4 - e⁴(0) - 1/2 - 1 = 5/2 > 0."),
    ]).toEqual([["g(-1)", 2.5]]);
    expect([
      ...ValueAgreement.computed(
        String.raw`\begin{aligned} f(3) &= 4 - e^{3-3}(3+1) - \frac{1}{2}(3)^2 \ &= 4 - 1 \cdot 4 - \frac{9}{2} \ &= -\frac{9}{2} \end{aligned}`,
      ),
    ]).toEqual([["f(3)", -4.5]]);
  });
});

describe("a chain broken by words", () => {
  it("ends at them", () => {
    expect(ValueAgreement.computed("mínimo relativo f(0) = 4 − e³ em x = 0.").size).toBe(0);
  });
});

describe("a matrix's rows (live test 2026-11-25)", () => {
  it("are not read as a chain «f(1) = …»", () => {
    expect(
      ValueAgreement.computed(String.raw`\begin{pmatrix}0\\f(1)\end{pmatrix}=\begin{pmatrix}3\\4\end{pmatrix}`).size,
    ).toBe(0);
  });
});
