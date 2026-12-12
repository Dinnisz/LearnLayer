// Overnight test of 2026-12-12: formulas set as pictures in a PDF with a text layer never reached the model. In the
// trigonometry quiz (03) the expression and options are images under the words; in the Word worksheet (26) each equation
// is a picture right of «Resolve a equação», outside the question's area. The words looked complete, so only they went.

import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { PDFQuestionReading } from "../anywhere/pdfQuestionRead";
import { Rects, type PageText, type Rect } from "../pdf/page";
import { examPath } from "../testing/exams";
import { greyRegionOfPdf } from "../testing/renderRegion";
import { pdfPages } from "../testing/testPages";
import { QuestionFigure } from "./questionFigure";
import { questionsOn } from "./questionDetector";
import { QuestionPages } from "./questionPages";

const fixture = (name: string) => `../fixtures/test-pdfs/teste-noturno/${name}.pdf`;

/** The question's area as an Alt-click on the PDF gives it, stretched over a picture beside its words. */
async function clickedAreas(path: string, page: PageText): Promise<{ label: string; area: Rect; stretched: Rect }[]> {
  const all = questionsOn(page);
  const out = [];
  for (const question of all) {
    const area = PDFQuestionReading.questionArea(question, all, [], page);
    const media = page.mediaBox;
    const strip = { x: area.x, y: area.y, width: media.x + media.width - 18 - area.x, height: area.height };
    const grey = await greyRegionOfPdf(path, page.index, strip, 1);
    out.push({ label: question.label, area, stretched: QuestionFigure.withInkBeside(area, strip, grey, page, 1) });
  }
  return out;
}

async function inkBeyondText(path: string, page: PageText, area: Rect): Promise<boolean> {
  const grey = await greyRegionOfPdf(path, page.index, area, 1);
  return QuestionFigure.hasInkBeyondText(grey, area, page, 1);
}

describe("formulas set as pictures", () => {
  it("stretch a question's area over the equation beside its words, and its picture goes", async () => {
    const path = fixture("26-exponenciais-logaritmos-estilo-word");
    const page = (await pdfPages(path))[0]!;
    const areas = await clickedAreas(path, page);
    expect(areas.map((item) => item.label)).toEqual(["1", "2", "3", "4", "5"]);
    for (const { label, area, stretched } of areas) {
      // The equations start at x = 225, past the words' end.
      expect(Rects.maxX(area), label).toBeLessThan(225);
      expect(Rects.maxX(stretched), label).toBeGreaterThan(280);
      const question = questionsOn(page).find((found) => found.label === label)!;
      expect(QuestionPages.textSuffices(question, [page]), label).toBe(true);
      expect(await inkBeyondText(path, page, stretched), label).toBe(true);
    }
  });

  it("under the words of a multiple choice send its picture", async () => {
    const path = fixture("03-escolha-multipla-trigonometria-formulas-imagem");
    const page = (await pdfPages(path))[0]!;
    for (const { label, stretched } of await clickedAreas(path, page))
      expect(await inkBeyondText(path, page, stretched), label).toBe(true);
  });

  it("are not found where the page has only text", async () => {
    const path = fixture("02-teste-mat12-derivadas-cotacoes");
    const page = (await pdfPages(path))[0]!;
    for (const { label, area, stretched } of await clickedAreas(path, page)) {
      expect(stretched, label).toEqual(area);
      expect(await inkBeyondText(path, page, area), label).toBe(false);
    }
  });

  const exam = examPath("EX-MatA635-F1-2026_net.pdf");
  it.skipIf(!existsSync(exam))(
    "leave a real exam's text-only items as they were",
    async () => {
      const pages = await pdfPages(exam);
      for (const page of pages.slice(1, 8)) {
        const all = questionsOn(page);
        for (const { label, area, stretched } of await clickedAreas(exam, page)) {
          expect(stretched, `p${page.index + 1} ${label}`).toEqual(area);
          const question = all.find((found) => found.label === label)!;
          if (!QuestionPages.textSuffices(question, QuestionPages.pages(question, page))) continue;
          const own = QuestionPages.ownArea({ ...question, bounds: area });
          if (own) expect(await inkBeyondText(exam, page, own), `p${page.index + 1} ${label}`).toBe(false);
        }
      }
    },
    120000,
  );
});
