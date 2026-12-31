// The papers of the reading audit of 2026-12-30: what each one printed that the app read wrong, on small pages of its
// own, and the pages that look alike and must stay as they were.

import { describe, expect, it } from "vitest";
import { linesOf, Rects, type PageText } from "../pdf/page";
import { PDFQuestionReading } from "../anywhere/pdfQuestionRead";
import { documentTestPages, drawnTestPage, framedTestPage } from "../testing/testPages";
import { questionsOn } from "./questionDetector";
import { QuestionLabels } from "./questionLabels";
import { QuestionPages } from "./questionPages";
import { TextLayerMath } from "./textChecks";

const labels = (page: PageText) => questionsOn(page).map((question) => question.label);
const areaOf = (page: PageText, label: string) => {
  const all = questionsOn(page);
  const question = all.find((other) => other.label === label);
  if (!question) throw new Error(`missing ${label} in ${all.map((other) => other.label).join(", ")}`);
  return PDFQuestionReading.questionArea(question, all, [], page);
};

describe("symbols the text layer lost", () => {
  it("sends the picture when a symbol came as a control character or as a letter of a logic font", () => {
    expect(TextLayerMath.looksGarbled("Para todo o x \u0000 A, y é maior.")).toBe(true);
    expect(TextLayerMath.looksGarbled("P “ (Q / JR)")).toBe(true);
    expect(TextLayerMath.looksGarbled("P / Q")).toBe(true);
  });

  it("leaves quotes and bars of plain text alone", () => {
    expect(TextLayerMath.looksGarbled("O autor escreve “Quem vem lá?” e responde.")).toBe(false);
    expect(TextLayerMath.looksGarbled("O grupo A “Quinta” e/ou o grupo B.")).toBe(false);
    expect(TextLayerMath.looksGarbled("Linha um\n\tlinha dois")).toBe(false);
  });
});

describe("parts of a question under «Part A»", () => {
  const paper = () =>
    documentTestPages([
      "1. A ball is thrown from a tall building.\nPart A\nFind its speed when it lands.\nPart B\nFind the time it takes.",
      "Part C\nExplain what changes on the Moon.",
      "2. A car brakes on a wet road.\nPart A\nFind its acceleration.",
    ]);

  it("belongs to the numbered question, also on the next page", () => {
    const pages = paper();
    expect(labels(pages[0]!)).toEqual(["1", "1(A)", "1(B)"]);
    expect(labels(pages[1]!)).toEqual(["1(C)"]);
    expect(labels(pages[2]!)).toEqual(["2", "2(A)"]);
  });

  it("stays a section in a paper that has each one once", () => {
    const pages = documentTestPages([
      "Part A\n1. Read the text and answer.\n2. Say who wrote it.",
      "Part B\n1. Write a letter to a friend.",
    ]);
    expect(pages.flatMap(labels).some((label) => label.includes("("))).toBe(false);
  });
});

describe("numbers with no mark after them", () => {
  const priced = [
    "1 Work out the sum of the angles.\n[1 mark]\n2 Circle the largest number.\n[2 marks]",
    "3 (a) Write down the range.\n[1 mark]\n3 (b) Work out the mean.\n[2 marks]",
    "4 Here is a triangle.\n10 cm is its base.\n[3 marks]\n5 Solve the equation.\n[3 marks]",
  ];

  it("are questions in a paper that prices them and runs 1, 2, 3…", () => {
    const pages = documentTestPages(priced);
    expect(labels(pages[0]!)).toEqual(["1", "2"]);
    expect(labels(pages[1]!)).toEqual(["3", "3(a)", "3(b)"]);
    expect(labels(pages[2]!)).toEqual(["4", "5"]);
  });

  it("are not questions without marks, as in the numbered titles of notes", () => {
    const pages = documentTestPages(priced.map((text) => text.replace(/\[\d marks?\]/g, "Some words.")));
    expect(pages.flatMap(labels)).toEqual([]);
  });
});

describe("labels of the student's own tests", () => {
  it("reads «7 - (3 valores)», and not a subtraction", () => {
    const page = framedTestPage(
      "6) Considere o circuito seguinte.\n7 - (3 valores)\nImagine um processador com páginas de memória.",
    );
    expect(labels(page)).toEqual(["6", "7"]);
    expect(labels(framedTestPage("6) Calcule o valor de\n7 - (3 + x)\npara x igual a dois."))).toEqual(["6"]);
  });

  it("keeps a whole order as a part under «Preencha a tabela»", () => {
    const ask = "6) Preencha a tabela seguinte.";
    expect(
      QuestionLabels.isSubItem("Indique o número mínimo de bits que deve ter a palavra do programa.\n", ask, true),
    ).toBe(true);
    expect(QuestionLabels.isSubItem("Indique o domínio.\n", ask, true)).toBe(false);
  });

  it("does not take the end of a sentence, «0.53.», for a question", () => {
    const page = framedTestPage("1. A proporção fica entre 0.45 e\n0.53.\n2. Calcule a margem de erro.");
    expect(labels(page)).toEqual(["1", "2"]);
  });
});

describe("where a question ends", () => {
  it("does not stop at an exponent and its full stop", () => {
    const second = { text: "de domínio aberto é de classe C", x: 40, y: 680 };
    const alone = drawnTestPage([second], 12);
    const end = Rects.maxX(linesOf(alone, 0, alone.text.length)[0]!.bounds);
    const page = drawnTestPage(
      [
        { text: "1. Mostre que a função seguinte", x: 40, y: 700 },
        second,
        { text: "1.", x: end + 1, y: 687 },
        { text: "Justifique cada passo da resposta.", x: 40, y: 660 },
        { text: "2. Calcule a derivada da função.", x: 40, y: 600 },
      ],
      12,
    );
    expect(linesOf(page, 0, page.text.length).map((line) => line.text.trim())).toContain("1.");
    expect(areaOf(page, "1").y).toBeLessThan(660);
  });

  it("does not give a line to the next part for a circuit's values beside it", () => {
    const words = "d) Com base nos resultados, desenhe o";
    const alone = drawnTestPage([{ text: words, x: 76, y: 413 }], 12);
    const end = Rects.maxX(linesOf(alone, 0, alone.text.length)[0]!.bounds);
    const page = drawnTestPage(
      [
        { text: "5. Considere o circuito da figura.", x: 60, y: 480 },
        { text: "c) Determine a contribuição da fonte para a", x: 76, y: 444 },
        { text: "tensão Vab.", x: 96, y: 430 },
        { text: words, x: 76, y: 413 },
        { text: "circuito equivalente de Norton.", x: 96, y: 399 },
        { text: "VS = 4 V IS = 3 mA", x: end + 36, y: 423 },
      ],
      12,
    );
    expect(areaOf(page, "5(c)").y).toBeLessThan(430);
  });

  it("goes to the end of options that are drawings", () => {
    const page = drawnTestPage([
      { text: "7.3. Qual dos esquemas representa as linhas de campo?", x: 60, y: 780 },
      { text: "(A)", x: 180, y: 730 },
      { text: "H", x: 130, y: 670 },
      { text: "(B)", x: 420, y: 730 },
      { text: "H", x: 370, y: 670 },
      { text: "(C)", x: 180, y: 580 },
      { text: "H", x: 130, y: 520 },
      { text: "(D)", x: 420, y: 580 },
      { text: "H", x: 370, y: 520 },
    ]);
    expect(areaOf(page, "7.3").y).toBeLessThan(460);
  });

  it("sends the page with a question about a photograph", () => {
    const page = framedTestPage("5. A fotografia A mostra uma arriba. Identifique o agente erosivo.");
    expect(QuestionPages.textSuffices(questionsOn(page)[0]!, [page])).toBe(false);
  });
});
