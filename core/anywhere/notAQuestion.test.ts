import { describe, expect, it } from "vitest";
import { isNotAQuestion } from "./notAQuestion";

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
