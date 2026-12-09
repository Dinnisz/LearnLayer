// The last question on a page and the page's footer (Dinis, 2026-11-22: Preview, «19. Considere a sucessão real
// (u_n)… c) Mostre que (u_n) é convergente» was cropped down to the page number «4», with a wide blank gap).

import { describe, expect, it } from "vitest";
import { pageFromLines, Rects, type PageText } from "../pdf/page";
import { questionsOn } from "../problems/questionDetector";
import { PDFQuestionReading } from "./pdfQuestionRead";

function page(items: { text: string; x: number; y: number }[]): PageText {
  const pages: PageText[] = [];
  const lines = items.map((item) => ({ text: item.text, x: item.x, baseline: item.y, fontSize: 11 }));
  pages.push(pageFromLines(lines, { mediaBox: { x: 0, y: 0, width: 520, height: 800 }, pages: () => pages }));
  return pages[0]!;
}

const question19 = [
  { text: "18. Calcule o limite da sucessão de termo geral vn = (n + 1)/n.", x: 40, y: 700 },
  { text: "19. Considere a sucessão real (un) definida por u1 = 1 e un+1 = un/2 + 1.", x: 40, y: 640 },
  { text: "a) Mostre que un < 2 para todo o n.", x: 60, y: 615 },
  { text: "b) Mostre que (un) é crescente.", x: 60, y: 595 },
  { text: "c) Mostre que (un) é convergente e calcule o seu limite.", x: 60, y: 575 },
];

function areaOf(text: PageText, label: string) {
  const all = questionsOn(text);
  const question = all.find((q) => q.label === label);
  if (!question) throw new Error(`missing ${label} in ${all.map((q) => q.label).join(", ")}`);
  return PDFQuestionReading.questionArea(question, all, [], text);
}

describe("a question's area and the page footer", () => {
  it("ends at the question's last line, not at the page number far below it", () => {
    const area = areaOf(page([...question19, { text: "4", x: 255, y: 40 }]), "19");
    expect(Rects.minY(area)).toBeGreaterThan(560);
    expect(Rects.minY(area)).toBeLessThan(575);
  });

  it("never takes a running footer, but keeps the space under a question that names a figure", () => {
    const area = areaOf(
      page([
        { text: "19. Na Figura 3 está representado o gráfico da função f.", x: 40, y: 640 },
        { text: "Determine os zeros de f.", x: 60, y: 615 },
        { text: "Prova 635.V1/1.ª F. • Página 4/ 12", x: 180, y: 40 },
      ]),
      "19",
    );
    expect(Rects.minY(area)).toBeGreaterThan(52);
    expect(Rects.minY(area)).toBeLessThan(600);
  });

  // Dinis, 2026-12-08, «Try It - Reading a Velocity Graph.pdf»: the stage showed the graph only down to its time axis.
  // The axis numbers under it («0», «-2») have no text under them, and were taken for the page's footer.
  it("keeps a graph's axis numbers under the axis, and ends above the real footer", () => {
    const area = areaOf(
      page([
        { text: "1. The graph shows the velocity of a cart moving along a straight track.", x: 55, y: 524 },
        { text: "What is the cart’s displacement over the full interval shown?", x: 80, y: 489 },
        { text: "Velocity (m/s)", x: 109, y: 465 },
        { text: "4", x: 122, y: 424 },
        { text: "2 5 7", x: 223, y: 353 },
        { text: "Time (s)", x: 488, y: 339 },
        { text: "0", x: 122, y: 329 },
        { text: "-2", x: 118, y: 297 },
        { text: "1", x: 535, y: 56 },
      ]),
      "1",
    );
    expect(Rects.minY(area)).toBeLessThan(290);
    expect(Rects.minY(area)).toBeGreaterThan(60);
  });
});
