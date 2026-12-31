// Mac report 2026-11-23, B14: Geografia A 2026 1.1 rests on «Figura 1A», a page before. The figure is found on its
// page from its caption, its source and the text around it.

import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { linesOf } from "../pdf/page";
import { pdfPages } from "../testing/testPages";
import { figureOnPage, figuresElsewhere, namedFigures } from "./figureCrop";
import { examPath } from "../testing/exams";

describe("the figures a question names", () => {
  it("are read with their letters", () => {
    expect(namedFigures("1.1. De acordo com a Figura 1A, o ano…")).toEqual(["figura 1a"]);
    expect(namedFigures("Tendo em conta a informação das Figuras 1A e 1B")).toEqual(["figura 1a", "figura 1b"]);
    expect(namedFigures("No Documento 2 e na Tabela 1")).toEqual(["documento 2", "tabela 1"]);
    expect(namedFigures("Calcule f(3).")).toEqual([]);
  });
});

const exam = examPath("EX-GeoA719-F1-2026-V1_net.pdf");

describe.skipIf(!existsSync(exam))("a figure on another page", () => {
  it("is cut from its page: the chart over its caption, with its source", async () => {
    const page = (await pdfPages(exam))[3]!;
    const a = figureOnPage(page, "figura 1a")!;
    // Between the statement's last line (731) and the source under the caption (494).
    expect(a.y).toBeGreaterThan(485);
    expect(a.y).toBeLessThan(494);
    expect(a.y + a.height).toBeGreaterThan(700);
    expect(a.y + a.height).toBeLessThan(731);
    const b = figureOnPage(page, "figura 1b")!;
    expect(b.y).toBeLessThan(180);
    expect(b.y + b.height).toBeLessThan(494);
    expect(b.y + b.height).toBeGreaterThan(400);
    expect(figureOnPage(page, "figura 2")).toBeNull();
  });
});

describe.skipIf(!existsSync(exam))("a source printed over two lines", () => {
  it("goes whole with its figure", async () => {
    const page = (await pdfPages(exam))[7]!;
    const lines = linesOf(page, 0, page.text.length);
    const from = lines.findIndex((line) => /^\s*Fonte: DGEG/u.test(line.text));
    const last = lines.find((line, index) => index > from && line.text.includes("(Adaptado)"))!;
    expect(last.bounds.y).toBeLessThan(lines[from]!.bounds.y);
    const figure = figureOnPage(page, "figura 4")!;
    expect(figure.y).toBeLessThan(last.bounds.y);
    // And nothing of question 4.1, right under it.
    const next = lines.find((line) => line.text.includes("4.1."))!;
    expect(figure.y).toBeGreaterThan(next.bounds.y + next.bounds.height);
  });
});

describe.skipIf(!existsSync(exam))("the figures a question names on another page", () => {
  it("are found for Geografia A 2026 1.1 and 1.3", async () => {
    const pages = await pdfPages(exam);
    const page = pages[4]!;
    const questions = (await import("./questionDetector")).questionsOn(page);
    const first = questions.find((question) => question.label === "1.1")!;
    expect(figuresElsewhere(first, page).map((figure) => [figure.pageIndex, figure.name])).toEqual([[3, "figura 1a"]]);
    const third = questions.find((question) => question.label === "1.3")!;
    expect(figuresElsewhere(third, page).map((figure) => figure.name)).toEqual(["figura 1a", "figura 1b"]);
  });
});
