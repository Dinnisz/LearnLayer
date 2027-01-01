// Overnight test of 2026-12-12: worksheets print their data before «1.» with no number of their own («Em ℂ, considera
// z₁ = 1 + i e z₂ = 2 − 3i.», «O circuito da figura…» over the circuit). It went with no question, and the model
// answered that z₁ and z₂, or the circuit, were not given (cases 20a, 06b, 18a, 23a, 24a).

import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { PDFQuestionReading } from "../anywhere/pdfQuestionRead";
import { Rects } from "../pdf/page";
import { examPath, examsDir } from "../testing/exams";
import { framedTestPage, pdfPages } from "../testing/testPages";
import { isDataSentence, questionsOn } from "./questionDetector";
import { QuestionPages } from "./questionPages";

const fixture = (name: string) => `../fixtures/test-pdfs/teste-noturno/${name}.pdf`;
const placementOf = (page: Awaited<ReturnType<typeof pdfPages>>[number]) => ({
  page,
  pageUnitsPerPoint: 1,
  tx: 0,
  ty: Rects.maxY(page.mediaBox),
  residual: 0,
  anchors: 3,
});

describe("a worksheet's data before its first question", () => {
  it("goes with every question of the page, in its text and over its crop", async () => {
    const page = (await pdfPages(fixture("20-complexos-mat12")))[0]!;
    const all = questionsOn(page);
    expect(all.map((question) => question.label)).toEqual(["1", "2", "3", "4", "5", "6"]);
    for (const question of all) {
      expect(question.groupText, question.label).toContain("considera z₁ = 1 + i e z₂ = 2 − 3i");
      expect(question.statementBounds, question.label).not.toBeNull();
      // Above the question's own label.
      expect(question.statementBounds!.y, question.label).toBeGreaterThanOrEqual(Rects.maxY(question.labelBounds));
    }
    // An Alt-click on «2. Calcula |z₂|.» reads the data over it, and shows it as the statement.
    const made = PDFQuestionReading.make(all[1]!, page, placementOf(page))!;
    expect(made.exam.text).toContain("z₂ = 2 − 3i");
    expect(made.exam.text).toContain("2. Calcula |z₂|");
    expect(made.regions.length).toBe(2);
  });

  it("takes the figure between the data and the first question in the picture", async () => {
    const page = (await pdfPages(fixture("06-fisica-circuito-resistencias")))[0]!;
    const three = questionsOn(page).find((question) => question.label === "3")!;
    expect(three.groupText).toContain("O circuito da figura é constituído por um gerador ideal");
    const region = QuestionPages.region(page, three, page);
    // The circuit is drawn from y ≈ 568 to 721 (PDF points, y up): the picture holds it.
    expect(Rects.maxY(region)).toBeGreaterThan(721);
  });

  it("is not taken from a test's heading of instructions", async () => {
    const page = (await pdfPages(fixture("02-teste-mat12-derivadas-cotacoes")))[0]!;
    for (const question of questionsOn(page))
      if (question.label === question.group) expect(question.statementBounds, question.label).toBeNull();
    for (const name of ["icse-map45", "icse-t60"]) {
      const first = (await pdfPages(`../fixtures/test-pdfs/${name}.pdf`))[0]!;
      for (const question of questionsOn(first))
        if (question.label === question.group) expect(question.statementBounds, `${name} ${question.label}`).toBeNull();
    }
  });

  it.skipIf(!existsSync(examPath("EX-MatA635-F1-2026_net.pdf")))(
    "leaves the national exams' questions as they were",
    async () => {
      for (const name of [
        "EX-MatA635-F1-2026_net.pdf",
        "EX-FQA715-F1-2026-V1_net.pdf",
        "EX-Port639-F1-2026-V1_net.pdf",
      ]) {
        if (!existsSync(`${examsDir}/${name}`)) continue;
        for (const page of await pdfPages(examPath(name)))
          for (const question of questionsOn(page))
            if (question.label === question.group)
              expect(question.statementBounds, `${name} p${page.index + 1} ${question.label}`).toBeNull();
      }
    },
    120000,
  );
});

describe("a worksheet's data in one plain sentence", () => {
  it("is every question's statement, without the title or the name's line", () => {
    const page = framedTestPage(
      "Supply, Demand and Equilibrium\nThe venue has 10 seats.\nName:\n1. What is the equilibrium price? Explain.\n2. What would it be with 20 seats?",
    );
    const found = questionsOn(page);
    expect(found.map((question) => question.label)).toEqual(["1", "2"]);
    for (const question of found) expect(question.groupText.startsWith("The venue has 10 seats.\n")).toBe(true);
    expect(found[0]!.groupText).not.toContain("Supply");
  });

  it("is never what the exam says of itself", () => {
    for (const line of [
      "The paper has 12 pages.",
      "Each question is worth 5 marks.",
      "A prova tem 16 páginas.",
      "O teste é constituído por 3 grupos.",
      "Name: this is 10.",
    ])
      expect(isDataSentence(line)).toBe(false);
    expect(isDataSentence("A turma tem 24 alunos.")).toBe(true);
  });
});
