import { describe, expect, it } from "vitest";
import { isWordFormula, trailingProse } from "./formulaProse";

describe("a formula with a sentence at its end", () => {
  it("splits the sentence off", () => {
    expect(trailingProse(String.raw`f(c) = d \quad \text{pelo Teorema de Bolzano-Cauchy}`)).toEqual({
      math: "f(c) = d",
      prose: "pelo Teorema de Bolzano-Cauchy",
    });
    expect(trailingProse(String.raw`v = at,\ \text{com } v_0 = 0`).prose).toBeNull();
  });

  it("keeps units and single words in the formula", () => {
    for (const latex of [String.raw`d = 25\,\text{m}`, String.raw`x > 3 \text{ se }`, "a^2 + b^2 = c^2"])
      expect(trailingProse(latex)).toEqual({ math: latex, prose: null });
  });

  it("keeps a sentence the formula leads into with an arrow or a relation", () => {
    for (const latex of [
      String.raw`f''(x) > 0 \Rightarrow \text{concavidade para cima}`,
      String.raw`f'(x) = 0 \implies \text{ponto crítico em } x`,
      "x \\in \\text{intervalo dado aqui}",
    ])
      expect(trailingProse(latex)).toEqual({ math: latex, prose: null });
  });

  it("writes a subscript in the sentence out, since the caption is plain text", () => {
    expect(trailingProse(String.raw`m = f'(a) \quad \text{declive da tangente em x_0}`)).toEqual({
      math: "m = f'(a)",
      prose: "declive da tangente em x₀",
    });
  });
});

describe("a formula that is a sentence already", () => {
  it("keeps its last words, which finish it (MatA 2026 14, Formulas column)", () => {
    const latex = String.raw`f' \text{ muda de sinal em } c \Rightarrow f(c) \text{ é extremo}`;
    expect(trailingProse(latex)).toEqual({ math: latex, prose: null });
  });

  it("still splits a sentence off plain maths", () => {
    expect(trailingProse(String.raw`f(c) = d \quad \text{pelo Teorema de Bolzano}`).prose).toBe(
      "pelo Teorema de Bolzano",
    );
  });
});

describe("a formula of words", () => {
  it("is set as text, and a formula is not (Mac report 2026-11-23, B15)", () => {
    expect(isWordFormula(String.raw`\text{Crescimento Efetivo} = \text{Saldo Natural} + \text{Saldo Migratório}`)).toBe(
      true,
    );
    expect(isWordFormula(String.raw`\text{Densidade} = \frac{\text{massa}}{\text{volume}}`)).toBe(false);
    expect(isWordFormula("v = d/t")).toBe(false);
    expect(isWordFormula(String.raw`E_c = \frac{1}{2} m v^2`)).toBe(false);
  });
});
