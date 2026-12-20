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
