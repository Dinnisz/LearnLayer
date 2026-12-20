import { it, expect } from "vitest";
import { topics } from "./coverage.fixtures";
import { MetaphorSelector } from "./selection";
for (const [discipline, question, first] of topics)
  it(discipline + " · " + question, () => {
    const area =
      (
        {
          physics: "physicsChemistry",
          chemistry: "physicsChemistry",
          biology: "biologyGeology",
          geology: "biologyGeology",
          calculus: "math",
          math: "math",
          text: "reading",
        } as Record<string, string>
      )[discipline] ?? "other";
    const candidates = MetaphorSelector.candidates({
      question,
      area,
      doubt: discipline === "text" && first ? "Dá-me uma analogia" : null,
    });
    expect(candidates[0]?.id ?? "").toBe(first);
  });

import { writeFileSync } from "node:fs";
import { MetaphorCatalog } from "./catalog";
const subjects: Record<string, [string, number]> = {
  math: ["Matemática A", 85],
  calculus: ["Cálculo", 85],
  physics: ["Física", 85],
  chemistry: ["Química", 85],
  computing: ["Programação", 85],
  biology: ["Biologia", 70],
  geology: ["Geologia", 70],
  economics: ["Economia", 60],
  logic: ["Filosofia", 60],
  text: ["Texto", 0],
};
it("meets the minimum for each subject and documents each intentional omission", () => {
  expect(MetaphorCatalog.all()).toHaveLength(91);
  const lines = [
    "# Cobertura da biblioteca de metáforas 3D",
    "",
    "A amostra tem " +
      topics.length +
      " enunciados curtos. Mede a primeira candidata da aplicação em temas escolhidos a partir das explicações e de provas do secundário. As percentagens descrevem esta amostra e não estimam a frequência dos temas nos exames. Não medem a qualidade da narração ou a aceitação dos valores. Nas disciplinas de texto as três metáforas disponíveis só entram com pedido explícito.",
    "",
    "O teste selection.test.ts verifica ainda excertos dos exames locais de 2026 de Física e Química A, Matemática A, Biologia e Geologia e Português quando os ficheiros existem. Esses quatro casos ficam fora das percentagens.",
    "",
    "| Disciplina | Com metáfora | Total | Cobertura | Meta |",
    "| --- | ---: | ---: | ---: | ---: |",
  ];
  const detail: string[] = [];
  for (const [area, [label, minimum]] of Object.entries(subjects)) {
    const list = topics.filter((row) => row[0] === area);
    const hits = list.filter((row) => row[2]).length;
    const percent = (100 * hits) / list.length;
    expect(percent, label).toBeGreaterThanOrEqual(minimum);
    lines.push(
      "| " +
        [
          label,
          hits,
          list.length,
          percent.toFixed(1).replace(".", ",") + " %",
          minimum ? minimum + " %" : "Seletiva",
        ].join(" | ") +
        " |",
    );
    detail.push("", "## " + label, "", "| Enunciado | Primeira candidata ou motivo |", "| --- | --- |");
    for (const [, q, id, why] of list) {
      if (!id) expect(why).toBeTruthy();
      detail.push(
        "| " +
          q +
          " | " +
          (id ? "`" + id + "`" : (why?.startsWith("Falta") ? "Falta · " : "Sem metáfora por opção · ") + why) +
          " |",
      );
    }
  }
  if (process.env.METAPHOR_REPORT === "1")
    writeFileSync(
      "../docs/METAFORAS-3D-COBERTURA.md",
      [
        ...lines,
        ...detail,
        "",
        "Para regenerar em app, correr `METAPHOR_REPORT=1 npx vitest run core/metaphors/coverage.test.ts`.",
        "",
      ].join("\n"),
    );
});
