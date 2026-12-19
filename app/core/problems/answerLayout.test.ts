import { describe, expect, it } from "vitest";
import { AnswerLayout } from "./answerLayout";

describe("AnswerLayout", () => {
  it("keeps a plain sentence as one text block", () => {
    expect(AnswerLayout.blocks("A aceleração é $a = 4\\ \\text{m/s}^2$.")).toEqual([
      { kind: "text", text: "A aceleração é $a = 4\\ \\text{m/s}^2$." },
    ]);
  });

  it("sets a formula on its own line apart from the words", () => {
    expect(AnswerLayout.blocks("Usa-se a definição:\n$$a = \\frac{\\Delta v}{\\Delta t}$$\nque dá 4 m/s².")).toEqual([
      { kind: "text", text: "Usa-se a definição:" },
      { kind: "formula", latex: "a = \\frac{\\Delta v}{\\Delta t}" },
      { kind: "text", text: "que dá 4 m/s²." },
    ]);
  });

  it("reads \\[…\\] and a displayed formula written across lines", () => {
    expect(AnswerLayout.blocks("\\[x^2 = 4\\]")).toEqual([{ kind: "formula", latex: "x^2 = 4" }]);
    expect(AnswerLayout.blocks("$$\nf'(x) =\n 2x\n$$")).toEqual([{ kind: "formula", latex: "f'(x) = 2x" }]);
  });

  it("groups list items, bullets and numbers apart", () => {
    expect(AnswerLayout.blocks("Há dois casos:\n- $x > 0$\n- $x < 0$\n1. primeiro\n2) segundo")).toEqual([
      { kind: "text", text: "Há dois casos:" },
      { kind: "list", ordered: false, items: ["$x > 0$", "$x < 0$"] },
      { kind: "list", ordered: true, items: ["primeiro", "segundo"] },
    ]);
  });

  it("drops Markdown emphasis marks but not a product", () => {
    expect(AnswerLayout.blocks("**Resposta:** a = 2*b")).toEqual([{ kind: "text", text: "Resposta: a = 2*b" }]);
  });

  it("leaves a program untouched", () => {
    const code = "Assim:\n```python\nfor i in range(3):\n    print(i)\n```";
    expect(AnswerLayout.blocks(code)).toEqual([{ kind: "text", text: code }]);
  });

  it("gives nothing for an empty item", () => {
    expect(AnswerLayout.blocks("  \n ")).toEqual([]);
  });
});
