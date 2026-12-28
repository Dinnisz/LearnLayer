import { describe, expect, it } from "vitest";
import { PDFQuestionReading } from "../anywhere/pdfQuestionRead";
import { Rects, type PageText } from "../pdf/page";
import { drawnTestPage } from "../testing/testPages";
import { questionsOn } from "./questionDetector";

const stem = "A 6 Ω resistor and a 3 Ω resistor are connected in parallel to a 12 V battery.";
const partB = "(b) Find the total current supplied by the battery.";
const sheet = (extra: { text: string; x: number; y: number }[] = [], statement = stem, statementY = 660) =>
  drawnTestPage([
    { text: "Ideal battery and wires", x: 51, y: 733 },
    { text: "Name:", x: 51, y: 707 },
    { text: statement, x: 65, y: statementY },
    { text: "(a) Find the equivalent resistance of the circuit.", x: 51, y: 632 },
    { text: partB, x: 51, y: 604 },
    ...extra,
  ]);

/** What a click on the line of `label` lifts. */
function clicked(page: PageText, label: string) {
  const bounds = questionsOn(page).find((question) => question.label === label)!.labelBounds;
  const question = PDFQuestionReading.question({ x: 200, y: Rects.midY(bounds) }, page)!;
  const placement = { page, pageUnitsPerPoint: 1, tx: 0, ty: page.mediaBox.height, residual: 0, anchors: 5 };
  return PDFQuestionReading.make(question, page, placement)!;
}

describe("parts under a statement whose number is not in the text", () => {
  it("lifts the statement with the part clicked, and not the other parts", () => {
    const read = clicked(sheet(), "(b)");
    expect(read.exam.text).toBe(`${stem}\n${partB}`);
    expect(read.regions).toHaveLength(2);
  });

  it("leaves the page's heading and name line out", () => {
    for (const question of questionsOn(sheet())) {
      expect(question.groupText).toContain(stem);
      expect(question.groupText).not.toMatch(/Name|Ideal/u);
    }
  });

  it("takes nothing across a blank, nor a title", () => {
    expect(questionsOn(sheet([], stem, 690)).every((question) => question.statementBounds === null)).toBe(true);
    expect(questionsOn(sheet([], "Electric Circuits and Resistors")).every((q) => q.statementBounds === null)).toBe(
      true,
    );
  });

  it("stays off a numbered question after the parts", () => {
    const page = sheet([{ text: "2. Find the current when they are in series.", x: 51, y: 520 }]);
    expect(questionsOn(page).find((question) => question.label === "2")!.statementBounds).toBeNull();
  });
});
