import { expect, it } from "vitest";
import { renderToStaticMarkup } from "react-dom/server";
import { translatorFor } from "@core/i18n";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { review } from "@core/metaphors/metaphorLesson";
import { LessonBoard } from "./LessonBoard";

// When the last sentence names a quantity, the answer that closes it is that quantity.
const quantities: [RegExp, RegExp][] = [
  [/velocidade/i, /^\|?v/],
  [/acelera[cç][aã]o/i, /^a/],
  [/massa restante/i, /^m /],
  [/popula[cç][aã]o/i, /^N /],
  [/per[ií]odo/i, /^T /],
  [/corrente/i, /^I/],
  [/press[aã]o/i, /^p /],
  [/tens[aã]o/i, /^U/],
  [/[aâ]ngulo/i, /^θ/],
  [/energia/i, /^(E|ΔH)/],
  [/sílaba/i, /sílabas/],
];

const samples = import.meta.glob<{
  ctx: { questionText: string; work: string };
  analogy: { id: string };
  beats: { say: string }[];
}>("../../core/metaphors/fixtures/scores/*.json", { eager: true, import: "default" });
for (const { ctx, analogy, beats } of Object.values(samples)) {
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
      expect(html).not.toMatch(/metaphor\.|NaN|undefined|Infinity|\^|(^|[\s=>])-\d/);
      if (locale === "pt-PT") {
        const last = beats.at(-1)!.say,
          answer = html.replace(/<[^>]+>/g, "");
        for (const [named, shown] of quantities)
          if (named.test(last) && /\d/.test(answer)) expect(answer, id + ": «" + last + "»").toMatch(shown);
      }
      if (locale === "pt-PT" && spec.tier === "Q") expect(html).not.toMatch(/\d\.\d/);
    }
  });
}

it("names competitive inhibition in both locales for the blocked enzyme", () => {
  const key = "metaphor.lock-key-enzyme.blocked";
  expect(translatorFor("pt-PT", "windows")(key)).toBe("Inibição competitiva");
  expect(translatorFor("en", "windows")(key)).toBe("Competitive inhibition");
});

it("writes no result when the scene only tells the idea", () => {
  for (const { ctx, analogy } of Object.values(samples)) {
    const spec = MetaphorCatalog.byId(analogy.id)!;
    const metaphors = [{ id: analogy.id, version: MetaphorCatalog.version }];
    const state = review({ ...ctx, language: "pt", metaphors, ideaOnly: true }, analogy).state!;
    expect(state.idea, analogy.id).toBe(true);
    const t = translatorFor("pt-PT", "windows");
    const board = <LessonBoard {...{ spec, state, t }} shot={4} progress={1} linear={1} u={1} cast={[]} answer />;
    expect(renderToStaticMarkup(board), analogy.id).toBe("");
  }
});
