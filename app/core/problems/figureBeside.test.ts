// Figures printed beside a question, not under it (Hero practice exam, 2026-12-07): the stage lifted the statement
// and left the drawing on the page, or a sliver of it.

import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { greyRegionOfPdf } from "../testing/renderRegion";
import { pdfPages } from "../testing/testPages";
import { Rects } from "../pdf/page";
import { FigureBeside } from "./figureBeside";
import { questionsOn } from "./questionDetector";

const hero = fileURLToPath(new URL("../../../fixtures/test-pdfs/hero-practice-exam.pdf", import.meta.url));

describe("figures beside a question", () => {
  it("finds the figure of every question and part, with its labels, and keeps it out of the crops", async () => {
    const pages = await pdfPages(hero);
    const seen: string[] = [];
    for (const page of pages) {
      const questions = questionsOn(page);
      for (const question of questions) {
        const band = FigureBeside.band(question, questions, page)!;
        const grey = await greyRegionOfPdf(hero, page.index, band, 1);
        const figures = FigureBeside.ofGroup(FigureBeside.figures(band, page, grey, 1), question, questions);
        const crops = [question.bounds];
        const apart = FigureBeside.shownApart(figures, crops);
        expect(apart, question.label).toHaveLength(1);
        const figure = apart[0]!;
        // The drawing is right of the statement's column, and the crop no longer reaches into it.
        expect(figure.x, question.label).toBeGreaterThan(290);
        expect(
          Rects.intersection(FigureBeside.withoutFigure(question.bounds, apart), figure),
          question.label,
        ).toBeNull();
        seen.push(question.label);
      }
    }
    expect(seen.filter((label) => !label.includes("("))).toEqual(["1", "2", "3", "4", "5", "6"]);
  }, 60000);

  it("takes the labels round the drawing with it", async () => {
    const [page] = await pdfPages(hero);
    const questions = questionsOn(page!);
    const first = questions.find((question) => question.label === "1")!;
    const band = FigureBeside.band(first, questions, page!)!;
    const grey = await greyRegionOfPdf(hero, 0, band, 1);
    const [figure] = FigureBeside.figures(band, page!, grey, 1);
    // «z = 4 − x² − y²» at the top right and «x» at the bottom left are the figure's.
    expect(Rects.maxY(figure!)).toBeGreaterThan(688);
    expect(Rects.maxX(figure!)).toBeGreaterThan(540);
  }, 60000);
});
