// Review of 2026-11-23, B18: the French exam numbers its items again in each «Partie» (A, B, C), and its labels came
// out «1… 1… 1»: a click could open the item with the same number in another part. «Partie» heads a part as «Part»
// and «Parte» do, so each part's items carry its letter.

import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { pdfPages } from "../testing/testPages";
import { questionsOn } from "./questionDetector";
import { examPath } from "../testing/exams";

const exams = [examPath("EX-Fr517-F1-2026_net.pdf"), examPath("EX-Ing550-F1-2026_net.pdf")];

describe.skipIf(!exams.every((exam) => existsSync(exam)))("an exam in parts that number again", () => {
  it("has no label twice", async () => {
    for (const exam of exams) {
      const labels = (await pdfPages(exam)).flatMap((page) => questionsOn(page).map((question) => question.label));
      const repeated = labels.filter((label, index) => labels.indexOf(label) !== index);
      expect(repeated, exam).toEqual([]);
    }
  }, 60000);

  it("gives the French items their part", async () => {
    const pages = await pdfPages(exams[0]!);
    const labels = pages.flatMap((page) => questionsOn(page).map((question) => question.label));
    expect(labels).toContain("A.1");
    expect(labels).toContain("B.1");
    expect(labels).toContain("C.1");
  }, 60000);
});
