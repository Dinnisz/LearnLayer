import { it, expect } from "vitest";
import { readdirSync } from "node:fs";
import { MetaphorCatalog } from "./catalog";
import { MetaphorSelector } from "./selection";
import { integrated } from "./integrated";
import { score } from "./score";
import { topics } from "./coverage.fixtures";

it("marks exactly the scenes with a score and a reference lesson", () => {
  const lessons = readdirSync("core/metaphors/fixtures/scores/").map((f) => f.replace(/\.json$/, ""));
  for (const id of integrated) {
    expect(MetaphorCatalog.byId(id), id).toBeTruthy();
    expect(score(id), id).toBeTruthy();
    expect(lessons, id).toContain(id);
  }
});
it("never offers a scene that is not integrated", () => {
  const all = MetaphorCatalog.all().map((s) => s.id);
  expect(all.filter((id) => !integrated.has(id)).length).toBe(all.length - integrated.size);
  for (const [, question, expected] of topics)
    for (const emphasis of [undefined, "more"] as const) {
      const offered = MetaphorSelector.candidates({ question, emphasis, doubt: "Dá-me uma analogia" });
      for (const c of offered) expect(integrated.has(c.id), question + " → " + c.id).toBe(true);
      if (expected && !integrated.has(expected)) expect(offered.map((c) => c.id)).not.toContain(expected);
    }
});
