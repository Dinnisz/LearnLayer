// A maths question with no figure goes to Haiku even when its picture goes with it (Dinis, 2026-11-24). On the real
// exams: which items have a figure, and which model the first answer comes from, before and after.

import { appendFileSync, existsSync, writeFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { ModelRouting } from "../ai/modelRouting";
import { examPath, examsDir } from "../testing/exams";
import { greyRegionOfPdf } from "../testing/renderRegion";
import { pdfPages } from "../testing/testPages";
import { QuestionFigure } from "./questionFigure";
import { QuestionPages } from "./questionPages";
import { questionsOn, type ExamQuestion } from "./questionDetector";
import { Rects, type PageText } from "../pdf/page";

interface Row {
  label: string;
  page: number;
  hadPicture: boolean;
  named: boolean;
  ink: number;
  hasFigure: boolean;
  before: string;
  after: string;
}

async function rows(file: string): Promise<Row[]> {
  const path = examPath(file);
  const pages = await pdfPages(path);
  const out: Row[] = [];
  const seen = new Set<string>();
  for (const page of pages) {
    for (const question of questionsOn(page)) {
      if (seen.has(question.label)) continue;
      seen.add(question.label);
      out.push(await row(path, question, page));
    }
  }
  return out;
}

async function row(path: string, question: ExamQuestion, page: PageText): Promise<Row> {
  const pages = QuestionPages.pages(question, page);
  const hadPicture = !QuestionPages.textSuffices(question, pages);
  const region = QuestionPages.region(page, question, page);
  const grey = await greyRegionOfPdf(path, page.index, region, 1);
  const named = QuestionPages.namesFigure(question, pages);
  const area = QuestionFigure.searchArea(question, region, 1);
  const ink = area
    ? QuestionFigure.inkFigures(grey, region, page, 1).filter((figure) => Rects.intersection(figure, area) !== null)
        .length
    : 0;
  const hasFigure = hadPicture && QuestionFigure.hasFigure({ question, pages, page, region, grey, scale: 1 });
  const model = (figure: boolean) => ModelRouting.cheapFirstChoice("strong", "math", figure).model;
  return {
    label: question.label,
    page: page.index + 1,
    hadPicture,
    named,
    ink,
    hasFigure,
    before: model(hadPicture),
    after: model(hasFigure),
  };
}

const table = (name: string, found: Row[]) => {
  const lines = [
    `### ${name}`,
    "",
    "| Item | Pág. | Ia com imagem? | Tem figura agora? | Modelo antes | Modelo agora |",
  ];
  lines.push("|---|---|---|---|---|---|");
  for (const r of found)
    lines.push(
      `| ${r.label} | ${r.page} | ${r.hadPicture ? "sim" : "não"} | ${r.hasFigure ? "sim" : "não"}${r.named ? " (nomeada)" : r.ink > 0 ? " (tinta)" : ""} | ${r.before} | ${r.after} |`,
    );
  return lines.join("\n") + "\n\n";
};

describe.skipIf(!existsSync(examsDir))("which real exam items have a figure", () => {
  it("MatA 2026: the items with a figure keep Gemini, garbled maths alone goes to Haiku", async () => {
    const found = await rows("EX-MatA635-F1-2026_net.pdf");
    if (process.env.FIGURE_TABLE) {
      writeFileSync(process.env.FIGURE_TABLE, "");
      appendFileSync(process.env.FIGURE_TABLE, table("MatA 2026", found));
    }
    const by = (label: string) => found.find((r) => r.label.replace(/\.$/u, "") === label);
    // Item 10: the complex plane with A, B, C, D and P («Figura 5»).
    expect(by("10")?.hasFigure).toBe(true);
    expect(by("10")?.after).toBe(ModelRouting.gemini);
    // Never a figure where no picture goes.
    for (const r of found) if (!r.hadPicture) expect(r.hasFigure, r.label).toBe(false);
  }, 120000);

  it.skipIf(!existsSync(examPath("CDI3-2teste-2025-26.pdf")))(
    "CDI3: the differential equations have no figure",
    async () => {
      const found = await rows("CDI3-2teste-2025-26.pdf");
      if (process.env.FIGURE_TABLE) appendFileSync(process.env.FIGURE_TABLE, table("CDI3", found));
      for (const r of found) expect(r.hasFigure, r.label).toBe(false);
    },
    120000,
  );
});
