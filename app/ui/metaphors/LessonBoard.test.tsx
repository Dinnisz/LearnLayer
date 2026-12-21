import { expect, it } from "vitest";
import { renderToStaticMarkup } from "react-dom/server";
import { translatorFor } from "@core/i18n";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { review } from "@core/metaphors/metaphorLesson";
import { LessonBoard } from "./LessonBoard";

const samples = import.meta.glob<{ ctx: { questionText: string; work: string }; analogy: { id: string } }>(
  "../../core/metaphors/fixtures/scores/*.json",
  { eager: true, import: "default" },
);
for (const { ctx, analogy } of Object.values(samples)) {
  const id = analogy.id;
  it(id + " ends with a localised, verified answer", () => {
    const spec = MetaphorCatalog.byId(id)!;
    for (const locale of ["pt-PT", "en"] as const) {
      const info = review(
        { ...ctx, language: locale === "en" ? "en" : "pt", metaphors: [{ id, version: MetaphorCatalog.version }] },
        analogy,
      );
      expect(info.level).toBe("R0");
      const state = info.state!;
      const html = renderToStaticMarkup(
        <LessonBoard
          spec={spec}
          state={state}
          t={translatorFor(locale, "windows")}
          shot={4}
          progress={1}
          linear={1}
          u={1}
          cast={[]}
          answer
        />,
      );
      expect(html).toMatch(/^<mark class="met-answer">.+<\/mark>$/);
      expect(html).not.toMatch(/metaphor\.|NaN|undefined|Infinity/);
      if (locale === "pt-PT" && spec.tier === "Q") expect(html).not.toMatch(/\d\.\d/);
    }
  });
}

it("names competitive inhibition in both locales for the blocked enzyme", () => {
  const key = "metaphor.lock-key-enzyme.blocked";
  expect(translatorFor("pt-PT", "windows")(key)).toBe("Inibição competitiva");
  expect(translatorFor("en", "windows")(key)).toBe("Competitive inhibition");
});
