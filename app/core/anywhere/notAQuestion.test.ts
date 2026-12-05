import { describe, expect, it } from "vitest";
import { endsAnnouncingFormula, isNotAQuestion, saysQuestionCut } from "./notAQuestion";

describe("a reading that is not a question (Mac report 2026-11-23, A4 and B19)", () => {
  it("is an exam's instruction or a source's reference", () => {
    for (const text of [
      "Resolva os itens 2.1., 2.2. e 2.3. sem recorrer à calculadora.",
      "Na resposta aos itens de escolha múltipla, selecione a opção correta.",
      "T. Kuhn, A Estrutura das Revoluções Científicas, Lisboa, Guerra e Paz, 2009, p. 45 (adaptado)",
      "K. R. Popper, Conjecturas e Refutações, Coimbra, Almedina, 2003, pp. 51-52",
    ])
      expect(isNotAQuestion(text), text).toBe(true);
  });

  it("is never a question, an equation or a statement", () => {
    for (const text of [
      "2.2. Estude, no intervalo ]−∞, 3[, a função f quanto à monotonia.",
      "A car goes from 0 to 20 m/s in 5 s. What is its acceleration?",
      "x^2 - 4 = 0",
      "Segundo Kuhn (1962), a ciência normal resolve enigmas. Explique esta ideia.",
      "Considere a função f, de domínio ℝ, definida por f(x) = 2x + 1.",
      "Resolva a equação 2x + 1 = 5.",
    ])
      expect(isNotAQuestion(text), text).toBe(false);
  });
});

describe("half a question, cut before its formula (review of 2026-11-23, C3)", () => {
  it("is told apart", () => {
    expect(
      endsAnnouncingFormula(
        "Admita que o capital acumulado ao fim de 25 anos, C, em euros,\né dado, em função da taxa de juro anual, j, em percentagem, por",
      ),
    ).toBe(true);
    expect(endsAnnouncingFormula("2. Seja f a função, de domínio ℝ, definida por")).toBe(true);
    expect(endsAnnouncingFormula("Let f be the function defined by:")).toBe(true);
  });

  it("is never a whole question", () => {
    for (const text of [
      "é dado por C(j) = 500(1 + 100/j). Determine j.",
      "Determine o valor de j dado por tentativas.",
      "Resolva a equação 2x + 1 = 5.",
      "A curva é dada por y = x^2 + 1",
    ])
      expect(endsAnnouncingFormula(text), text).toBe(false);
  });
});

describe("an answer saying the question came cut (Mac report 2026-11-23, A6)", () => {
  it("is told apart", () => {
    expect(saysQuestionCut("Não é possível resolver esta parte: o enunciado chega cortado e falta a tabela.")).toBe(
      true,
    );
    expect(saysQuestionCut("The question is incomplete: the options are missing.")).toBe(true);
    // Mat A 2026 item 12 read cut: the answer assumed deposits at the end of each year (1,483 %, not 1,375 %).
    expect(
      saysQuestionCut(
        "Pressuposto (o enunciado completo não está visível): 25 depósitos anuais iguais, feitos no fim de cada ano.",
      ),
    ).toBe(true);
    expect(saysQuestionCut("Assumption (the full statement is not visible): deposits at the end of each year.")).toBe(
      true,
    );
    expect(saysQuestionCut("O ponto P não está visível na figura, mas a reta passa por ele.")).toBe(false);
    expect(saysQuestionCut("A função é crescente em [0, 3[.")).toBe(false);
    expect(saysQuestionCut("O texto refere um corte de energia.")).toBe(false);
  });
});
