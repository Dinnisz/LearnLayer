import { describe, expect, it } from "vitest";
import type { Card } from "../problems/problemSolution";
import { solutionText } from "./report";

const card = (over: Partial<Card>): Card => ({
  title: "Passo",
  note: null,
  latex: "",
  branches: null,
  quotes: null,
  say: null,
  highlight: null,
  focus: null,
  yaw: null,
  figureHighlight: null,
  assembleStep: null,
  ...over,
});
const answer = { text: "a = 4 m/s²", expression: "4" };

describe("solutionText", () => {
  it("writes the answer, then each card with its formula and reason", () => {
    const cards = [
      card({ title: "Variação da velocidade", latex: "\\Delta v = 20", note: "Parte do repouso." }),
      card({ title: "Aceleração", latex: "a = 4" }),
    ];
    expect(solutionText({ answer, cards, steps: ["ignored"], paragraphs: null })).toBe(
      "a = 4 m/s²\n\n1. Variação da velocidade\n\\Delta v = 20\nParte do repouso.\n\n2. Aceleração\na = 4",
    );
  });

  it("falls back to the text steps, and adds a written answer's paragraphs", () => {
    expect(
      solutionText({ answer, cards: [], steps: ["Divide."], paragraphs: [{ text: "O narrador.", uses: [] }] }),
    ).toBe("a = 4 m/s²\n\n1. Divide.\n\nO narrador.");
  });
});
