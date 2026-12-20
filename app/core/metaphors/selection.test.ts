import { existsSync } from "node:fs";
import { expect, it } from "vitest";
import { examPath } from "../testing/exams";
import { pdfPages } from "../testing/testPages";
import { MetaphorSelector } from "./selection";
for (const [file, area, phrase, expected] of [
  ["EX-FQA715-F1-2026-V1_net.pdf", "physicsChemistry", "energia mecânica", "ball-landscape"],
  ["EX-MatA635-F1-2026_net.pdf", "math", "uma progressão geométrica", "half-cake-series"],
  ["EX-BG702-F1-2026-V1_net.pdf", "biologyGeology", "nos ribossomas", "recipe-photocopy-protein"],
  ["EX-Port639-F1-2026-V1_net.pdf", "reading", "texto", ""],
]) {
  const path = examPath(file);
  it.runIf(existsSync(path))("selects from " + file, async () => {
    const text = (await pdfPages(path))
      .map((p) => p.text)
      .join(" ")
      .replace(/\s+/gu, " ")
      .toLowerCase();
    const at = text.indexOf(phrase);
    expect(at).toBeGreaterThanOrEqual(0);
    const question = text.slice(Math.max(0, at - 28), at + phrase.length + 35);
    expect(MetaphorSelector.candidates({ question, area })[0]?.id ?? "").toBe(expected);
  });
}
