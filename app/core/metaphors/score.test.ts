import { invariantFailure } from "./invariants";
import { it, expect } from "vitest";
import { readdirSync, readFileSync } from "node:fs";
import { MetaphorSelector } from "./selection";
import { MetaphorCatalog } from "./catalog";
import { validate } from "./metaphorLesson";
import { moment, type Moment } from "./metaphorScript";
import { MascotLessons } from "../lesson/mascotLesson";
import { guide } from "./guides";
import { candidateBlock } from "./metaphorPrompt";
import { drawn, traceLesson } from "./diagnostics";
import { score } from "./score";

it("gives every action a timed guide ending at its settled pose", () => {
  for (const scene of MetaphorCatalog.all())
    for (const action of scene.actions) expect(guide(scene, action), scene.id + "." + action.id).toContain("100%");
});
const dir = "core/metaphors/fixtures/scores/";
for (const file of readdirSync(dir))
  it("plays and verifies the entire score for " + file, () => {
    const raw = JSON.parse(readFileSync(dir + file, "utf8"));
    const ctx = {
      ...raw.ctx,
      language: "pt",
      metaphors: MetaphorSelector.scored({ question: raw.ctx.questionText, work: raw.ctx.work }),
    };
    const lesson = MascotLessons.decode(JSON.stringify({ ...raw, summary: null }));
    const out = validate(ctx, lesson);
    const spec = MetaphorCatalog.byId(raw.analogy.id)!;
    expect(candidateBlock(spec.id)).toContain(score(spec.id)!.row);
    expect(out.review?.playable, JSON.stringify(out.review)).toBe(true);
    const state = out.review!.state!;
    if (spec.tier === "Q")
      for (const [key, value] of Object.entries(spec.derive(state.values, state.variant))) {
        expect(state.values[key], key).toBeCloseTo(value!);
        if (state.readouts[key]) expect(state.readouts[key]).not.toMatch(/NaN|undefined|Infinity/);
      }
    expect(lesson.beats.map((b) => b.scene)).toEqual(score(spec.id, state.variant)!.shots);
    const trace: object[] = [];
    traceLesson((entry) => trace.push(entry), ctx, "fixture", out, JSON.stringify(raw));
    expect(trace).toHaveLength(1);
    expect(trace[0]).toMatchObject({
      model: "fixture",
      raw: { analogy: raw.analogy, scenes: raw.beats.map((b: { scene: unknown }) => b.scene) },
    });
    let prev: Moment | null = null;
    for (const [i, b] of out.beats.entries()) {
      const m: Moment = moment(out.review, b, prev)!;
      expect(m.scene.shot).toBe(i);
      drawn(m.scene, "webgl");
      drawn(m.scene, "poster");
      expect(trace).toHaveLength(i + 2);
      expect(trace[i + 1]).toMatchObject({ beat: i, drawn: m.scene, mode: "webgl" });
      if (prev) {
        const act = spec.actions.find((a) => a.id === prev!.scene.action)!;
        expect(m.start).toEqual(spec.simulate(prev.state, act.id, act.seconds * prev.scene.to!));
      }
      prev = m;
    }
    expect(validate(ctx, { ...lesson, beats: lesson.beats.slice(0, 2) }).review?.playable).toBe(false);
    // A silent sentence never carries a scene; the other sentences still stage the analogy.
    const silent = validate(
      ctx,
      (() => {
        const l = structuredClone(lesson);
        l.beats[2].say = " ";
        return l;
      })(),
    );
    expect(silent.beats[2]!.scene).toBeNull();
    expect(silent.review?.playable).toBe(true);
    // A degenerate interval is fitted to the score's own step, never played as given.
    const invalid = structuredClone(lesson);
    invalid.beats[2].scene!.to = invalid.beats[2].scene!.from;
    const fitted = validate(ctx, invalid);
    expect(fitted.review?.playable).toBe(true);
    for (const b of fitted.beats) if (b.scene) expect(b.scene.to).toBeGreaterThan(b.scene.from!);
  });
it("selects the absorption score only for an upward jump", () => {
  const raw = JSON.parse(readFileSync(dir + "energy-stairs.json", "utf8"));
  const id = raw.analogy.id;
  const questionText = raw.ctx.questionText
    .replace("n = 3 para o nível n = 2", "n = 2 para o nível n = 3")
    .replace("emitida", "absorvida");
  const ctx = {
    questionText,
    work: "",
    language: "pt" as const,
    metaphors: MetaphorSelector.scored({ question: questionText }),
  };
  const lesson = MascotLessons.decode(JSON.stringify({ ...raw, summary: null }));
  expect(validate(ctx, lesson).review?.playable).toBe(false);
  const plan = score(id, null, true)!;
  expect(candidateBlock(id)).toContain(plan.row);
  lesson.beats.forEach((b, i) => {
    b.scene = plan.shots[i];
  });
  expect(validate(ctx, lesson).review?.playable).toBe(true);
});
it("finishes a score whose last shot the model left out after the limit beat", () => {
  const raw = JSON.parse(readFileSync(dir + "car-prediction-taylor.json", "utf8"));
  const ctx = {
    ...raw.ctx,
    language: "pt",
    metaphors: MetaphorSelector.scored({ question: raw.ctx.questionText, work: raw.ctx.work }),
  };
  const lesson = MascotLessons.decode(JSON.stringify({ ...raw, summary: null }));
  const shots = lesson.beats.map((b) => b.scene);
  const at = lesson.beats.findIndex((b) => b.scene) + 4;
  // As in the live reply: four exact shots, then a spoken sentence with no scene.
  lesson.beats[at] = { ...lesson.beats[at]!, kind: "explain", scene: null };
  const out = validate(ctx, lesson);
  expect(out.review?.playable, JSON.stringify(out.review)).toBe(true);
  expect(out.beats[at]!.scene).toMatchObject({ ...shots[at], shot: 4 });
  // A part the score does not expect at that step is kept when the scene has it: the camera follows the sentence.
  const other = structuredClone(lesson);
  other.beats[at - 2]!.scene!.part = "car";
  expect(validate(ctx, other).beats[at - 2]!.scene).toMatchObject({ part: "car", shot: 2 });
});
it("accepts the limit sentence on the last shot, as in the live Taylor reply", () => {
  const raw = JSON.parse(readFileSync(dir + "car-prediction-taylor.json", "utf8"));
  const ctx = {
    ...raw.ctx,
    language: "pt",
    metaphors: MetaphorSelector.scored({ question: raw.ctx.questionText, work: raw.ctx.work }),
  };
  const lesson = MascotLessons.decode(JSON.stringify({ ...raw, summary: null }));
  const start = lesson.beats.findIndex((b) => b.scene);
  lesson.beats[start + 3]!.kind = "analogy";
  lesson.beats[start + 4]!.kind = "limit";
  expect(validate(ctx, structuredClone(lesson)).review?.playable).toBe(true);
  // The limit sentence may sit anywhere among the staged ones; the score's steps keep their order.
  const two = structuredClone(lesson);
  two.beats[start + 3]!.kind = "limit";
  const out = validate(ctx, two);
  expect(out.review?.playable).toBe(true);
  expect(out.beats.filter((b) => b.scene).map((b) => b.scene!.shot)).toEqual([0, 1, 2, 3, 4]);
});
it.each([
  ["lock-key-enzyme", "blocked", "inhibitor", "lock"],
  ["restaurant-queue", "rates", "rush", "queue"],
  ["restaurant-queue", "lifo", "replayOps", "plateStack"],
  ["rain-net", "closed", "close", "box"],
  ["rain-net", "flip", "flip", "ring"],
])("stages the visible closing piece for %s (%s)", (id, variant, action, part) => {
  const plan = score(id, variant)!;
  expect(plan.shots).toHaveLength(5);
  expect(plan.shots[4]).toMatchObject({ action, part, to: 1 });
  expect(candidateBlock(id)).toContain(plan.row);
});

it.each([
  ["galton-board", "n", 7],
  ["sandwich-limiting", "A", 8],
  ["doubling-jar", "t", 18],
] as const)("rejects an experiment outside the fixed geometry of %s", (id, key, n) => {
  const spec = MetaphorCatalog.byId(id)!;
  const values = Object.fromEntries(Object.entries(spec.params).map(([k, p]) => [k, p.default]));
  expect(invariantFailure(spec, { ...values, [key]: n }, "standard", "")).toBe("Geometry mismatch");
});

import { shots } from "./shots";
it("tells the model what each shot shows in the words of the reference lesson", () => {
  const files = readdirSync(dir).map((f) => f.replace(/\.json$/, ""));
  expect(Object.keys(shots).sort()).toEqual(files.sort());
  for (const id of files) {
    const raw = JSON.parse(readFileSync(dir + id + ".json", "utf8"));
    const said: string[] = raw.beats.filter((b: { scene: unknown }) => b.scene).map((b: { say: string }) => b.say);
    said.forEach((say, i) => {
      const pattern = shots[id]![i]!.replace(/[.*+?^${}()|[\]\\]/g, "\\$&").replace(/\bN\b/g, ".+");
      expect(say, id + " shot " + (i + 1)).toMatch(new RegExp("^" + pattern + "$"));
    });
  }
});
