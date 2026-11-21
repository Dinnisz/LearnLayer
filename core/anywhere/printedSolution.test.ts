// A worksheet prints each problem's solution under it (EO sheet, «Solução do problema 3.2.9»): an Alt-click on the
// problem reads the problem only, so the crop and the text sent to the model never give the answers away (Mac report B).

import { describe, expect, it } from "vitest";
import { pageFromLines, type PageText } from "../pdf/page";
import { PDFQuestionReading } from "./pdfQuestionRead";
import type { LocatorLine } from "./questionRegion";

const items: { text: string; x: number; y: number }[] = [
  { text: "Problema 3.2.9", x: 40, y: 560 },
  { text: "O circuito da figura ao lado possui as resistências R1 = 100 Ω e R2 = 50 Ω.", x: 40, y: 544 },
  { text: "Determine:", x: 40, y: 528 },
  { text: "a. a corrente elétrica que passa em cada uma das resistências.", x: 40, y: 512 },
  { text: "b. a diferença de potencial entre os pontos A e B.", x: 40, y: 496 },
  { text: "Solução do problema 3.2.9", x: 40, y: 470 },
  { text: "a. i1 = 60 mA ; i2 = 50 mA", x: 40, y: 454 },
  { text: "b. Vab = V2 + V3 = 9 V", x: 40, y: 438 },
  { text: "Problema 3.2.10", x: 40, y: 400 },
  { text: "Considere o circuito da figura ao lado, com uma bateria de 12 V.", x: 40, y: 384 },
];

function document(): PageText[] {
  const pages: PageText[] = [];
  const lines = items.map((item) => ({ text: item.text, x: item.x, baseline: item.y, fontSize: 11 }));
  pages.push(pageFromLines(lines, { mediaBox: { x: 0, y: 0, width: 520, height: 600 }, pages: () => pages }));
  return pages;
}

const zoom = 1.2;
const offset = { x: 200, y: 60 };
const screenLines: LocatorLine[] = items.map((item) => ({
  text: item.text,
  rect: {
    x: offset.x + item.x * zoom,
    y: offset.y + (600 - item.y - 11) * zoom,
    width: Array.from(item.text).length * 5 * zoom,
    height: 11 * zoom,
  },
}));

describe("a problem with its printed solution under it", () => {
  it("is read without the solution", () => {
    const point = { x: offset.x + 120 * zoom, y: offset.y + (600 - 540) * zoom };
    const found = PDFQuestionReading.read(screenLines, point, document());
    expect(found).not.toBeNull();
    expect(found!.exam.label).toBe("3.2.9");
    expect(found!.exam.text).toContain("b. a diferença de potencial");
    expect(found!.exam.text).not.toContain("Solução");
    expect(found!.exam.text).not.toContain("60 mA");
  });
});
