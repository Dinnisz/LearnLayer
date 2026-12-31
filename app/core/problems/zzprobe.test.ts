import { it } from "vitest";
import { pdfPages } from "../testing/testPages";
import { questionsOn } from "./questionDetector";
it("probe", async () => {
  const pages = await pdfPages("exames/Teste-figuras-novas.pdf");
  for (const page of pages) for (const q of questionsOn(page))
    console.log(JSON.stringify({ l: q.label, g: q.group, st: !!q.statementBounds, gt: q.groupText.slice(0, 120) }));
}, 60000);
