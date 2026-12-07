// The group's statement lifted over a part holds none of the parts in between (Dinis, 2026-12-07, Chemistry test 2):
// on 1(b), the statement's crop ran into the tops of (a)'s letters.

import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { pdfPages } from "../testing/testPages";
import { linesOf, Rects } from "../pdf/page";
import { questionsOn } from "./questionDetector";

const chemistry = fileURLToPath(new URL("../../../fixtures/test-pdfs/chemistry-bonding.pdf", import.meta.url));

describe("a part's statement crop", () => {
  it("ends above the first part's line", async () => {
    const [page] = await pdfPages(chemistry);
    const questions = questionsOn(page!);
    const partB = questions.find((question) => question.label === "1(b)")!;
    const statement = partB.statementBounds!;
    const partA = linesOf(page!, 0, page!.text.length).find((line) => line.text.startsWith("(a)"))!;
    const ammonia = linesOf(page!, 0, page!.text.length).find((line) => line.text.startsWith("Ammonia"))!;
    expect(Rects.minY(statement)).toBeLessThanOrEqual(Rects.minY(ammonia.bounds));
    expect(Rects.minY(statement)).toBeGreaterThanOrEqual(Rects.maxY(partA.bounds));
  });
});
