import { it, expect } from "vitest";
import { MetaphorSelector } from "./selection";
import { MetaphorCatalog } from "./catalog";
import { candidateBlock } from "./metaphorPrompt";
import { grounded } from "./binding";
import { MascotLessonPrompt } from "../lesson/mascotLessonPrompt";
import { MascotLessons } from "../lesson/mascotLesson";
import { LessonRequests, type LessonRequest } from "../lesson/mascotLessonProvider";
import fixture from "./fixtures/parallel-ohm.lesson.json";
import { validate, review } from "./metaphorLesson";
const questionText = "Duas resistências, R₁ = 6 Ω e R₂ = 3 Ω, estão ligadas em paralelo a uma pilha de 12 V.";
const work = "Step 1: R_eq = 2 Ω\nStep 2: I = 6 A";
const candidates = MetaphorSelector.candidates({ question: questionText, area: "physicsChemistry" });
const ctx: LessonRequest = {
  questionText,
  work,
  language: "pt",
  metaphors: candidates,
  subject: "Física",
  solutionTexts: [],
  doubt: null,
  optionLines: {},
  optionLetters: [],
  needsStrongModel: false,
  correctOption: null,
};
const lesson = MascotLessons.decode(JSON.stringify(fixture));
it("checks candidates, preferences, reading and explicit requests", () => {
  expect(candidates[0].id).toBe("water-circuit");
  const ids = (question: string) => MetaphorSelector.candidates({ question }).map((c) => c.id);
  expect(ids("A constante de tempo de um condensador")).toContain("bucket-rate");
  expect(ids("corrente num condensador")).not.toContain("water-circuit");
  expect(MetaphorSelector.candidates({ question: questionText, area: "reading" })).toEqual([]);
  expect(MetaphorSelector.candidates({ question: questionText, emphasis: "less" })).toEqual([]);
  expect(
    MetaphorSelector.candidates({ question: questionText, emphasis: "less", doubt: "Dá-me uma analogia" }),
  ).toHaveLength(1);
  expect(ids("Simplifica (x+2)(x−2)")).toEqual([]);
});
it("grounds normalized symbols and scaled SI quantities together", () => {
  for (const [id, param, symbol, value, unit, page] of [
    ["water-circuit", "r2", "R_2", 3000, "Ω", "R₂ = 3 kΩ"],
    ["water-circuit", "flow", "I", 0.003, "A", "I = 3 mA"],
    ["bucket-rate", "area", "C", 0.000004, "F", "C = 4 µF"],
    ["bucket-rate", "sourceLevel", "ε", 10, "V", "\\varepsilon = 10 V"],
    ["restaurant-queue", "arrivalRate", "λ", 3, "1/min", "λ = 3 min⁻¹"],
  ] as const) {
    const spec = MetaphorCatalog.byId(id)!;
    expect(grounded({ symbol, param, value, unit }, spec.params[param], page), page).toBe(true);
    expect(grounded({ symbol, param, value: value + 22, unit }, spec.params[param], page)).toBe(false);
  }
});
it("validates R0, R1, R2 and supplies a missing spoken limit", () => {
  const ok = validate(ctx, lesson);
  expect(ok.review?.level).toBe("R0");
  expect(ok.review?.state?.readouts.flow).toBe("6 A");
  expect(validate({ ...ctx, work: "I = 7 A" }, lesson).review?.level).toBe("R1");
  expect(validate({ ...ctx, metaphors: [] }, lesson).review?.level).toBe("R2");
  const broken = structuredClone(lesson);
  broken.analogy!.bindings[1].value = 3;
  broken.beats = broken.beats.filter((b) => b.kind !== "limit");
  const corrected = validate(ctx, broken);
  expect(corrected.analogy?.bindings.map((b) => b.param)).not.toContain("r1");
  expect(corrected.beats.at(-1)?.kind).toBe("limit");
  expect(corrected.beats.at(-1)?.say).toContain("cano");
  expect(MetaphorCatalog.byId("restaurant-queue")!.check({ size: 7, arrivalRate: 3, wait: 2 })?.ok).toBe(false);
});
it("drops a third scene and forbids a cut during ordinary beats", () => {
  const b = lesson.beats[1];
  const { beats } = validate(ctx, { ...lesson, beats: [{ ...b, scene: lesson.beats[2].scene }, b, b] });
  expect(beats[0].scene).toBeNull();
  expect(beats[1].scene?.action).toBe("open");
  expect(beats[2].scene).toBeNull();
});
it("keeps the v16 schema strict, compact and stable", async () => {
  expect(MascotLessonPrompt.version).toBe("16");
  function strict(value: unknown) {
    if (!value || typeof value !== "object") return;
    if ("properties" in value) {
      const keys = Object.keys(value.properties as object);
      expect(value).toMatchObject({ additionalProperties: false, required: expect.arrayContaining(keys) });
    }
    Object.values(value).forEach(strict);
  }
  strict(MascotLessonPrompt.schema);
  expect(MascotLessons.decode(JSON.stringify({ ...fixture, analogy: undefined })).analogy?.id).toBeNull();
  expect(MascotLessonPrompt.system("en")).not.toContain("gargalo");
  for (const s of MetaphorCatalog.all()) expect(candidateBlock(s.id).length).toBeLessThanOrEqual(1200);
  expect(LessonRequests.userText(ctx)).toContain("water-circuit");
  expect(LessonRequests.userText(ctx)).not.toContain("restaurant-queue");
  expect(await LessonRequests.key(ctx)).not.toBe(await LessonRequests.key({ ...ctx, metaphors: [] }));
  expect(await LessonRequests.key({ ...ctx, metaphors: [] })).toBe(
    await LessonRequests.key({ ...ctx, metaphors: undefined }),
  );
});

it("never labels an unrelated curve with the derivative of the preview curve", () => {
  const id = "zoom-lens-tangent";
  const run = (formula: string) =>
    review(
      { ...ctx, questionText: formula + "\nx = 2", work: "", metaphors: [{ id, version: MetaphorCatalog.version }] },
      { id, variant: "square", bindings: [{ param: "x", symbol: "x", value: 2, unit: "" }] },
    );
  expect(run("f(x) = x²").level).toBe("R0");
  expect(run("f(x) = x² + x")).toMatchObject({ level: "R1", state: { readouts: {} } });
  expect(run("f(x) = 2x²").state?.readouts).toEqual({});
  expect(run("f(x) = sin(x)").level).toBe("R1");
});
it("does not substitute preview flows for an incomplete accumulation", () => {
  const id = "bucket-rate";
  const result = review(
    { ...ctx, questionText: "t = 2 s", work: "", metaphors: [{ id, version: MetaphorCatalog.version }] },
    { id, variant: "accumulate", bindings: [{ param: "tEnd", symbol: "t", value: 2, unit: "s" }] },
  );
  expect(result.level).toBe("R1");
  expect(result.state?.readouts).toEqual({});
});
