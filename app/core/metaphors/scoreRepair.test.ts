import { it, expect } from "vitest";
import { readdirSync, readFileSync } from "node:fs";
import { MetaphorSelector } from "./selection";
import { MetaphorCatalog } from "./catalog";
import { validate } from "./metaphorLesson";
import { MascotLessons, type MascotLesson, type LessonBeat } from "../lesson/mascotLesson";
import { score } from "./score";

// Offline harness: every recorded score lesson, bent the ways live models bend it.
const dir = "core/metaphors/fixtures/scores/";
const files = readdirSync(dir);
function load(file: string) {
  const raw = JSON.parse(readFileSync(dir + file, "utf8"));
  const ctx = {
    ...raw.ctx,
    language: "pt" as const,
    metaphors: MetaphorSelector.candidates({ question: raw.ctx.questionText, work: raw.ctx.work }),
  };
  const lesson = MascotLessons.decode(JSON.stringify({ ...raw, summary: null }));
  return { ctx, lesson, id: raw.analogy.id as string };
}
const spoken = (say: string): LessonBeat => ({ kind: "explain", say, show: [], calc: null, check: null, scene: null });
type Mutation = [string, (l: MascotLesson) => void];
const tolerated: Mutation[] = [
  ...[0, 1, 2, 3, 4].map((k): Mutation => [
    "drop step " + k,
    (l) => {
      l.beats[k]!.scene = null;
      l.beats.push(spoken("E chegamos ao resultado."));
    },
  ]),
  [
    "limit last",
    (l) => {
      l.beats[3]!.kind = "analogy";
      l.beats[4]!.kind = "limit";
    },
  ],
  [
    "merge steps 1 and 2",
    (l) => {
      l.beats[1]!.scene = { ...l.beats[1]!.scene!, to: l.beats[2]!.scene!.to };
      if (l.beats[2]!.scene!.action !== l.beats[1]!.scene!.action) l.beats[1]!.scene!.to = 1;
      l.beats.splice(2, 1);
    },
  ],
  [
    "extra beat",
    (l) => l.beats.splice(3, 0, { ...structuredClone(l.beats[2]!), say: "Repara outra vez nesta parte." }),
  ],
  [
    "shifted intervals",
    (l) => {
      for (const b of l.beats)
        if (b.scene) {
          b.scene.from = Math.min(1, b.scene.from! + 0.02);
          b.scene.to = Math.min(1, b.scene.to! + 0.02);
        }
    },
  ],
  ["other break", (l) => void (l.analogy!.breaks = "an invented break")],
];
for (const file of files)
  for (const [name, mutate] of tolerated)
    it(file + " still plays with " + name, () => {
      const { ctx, lesson, id } = load(file);
      mutate(lesson);
      const out = validate(ctx, lesson);
      const plan = score(id, out.analogy?.variant)!;
      const actions = new Set(plan.shots.map((s) => s.action));
      const drawn = out.beats.flatMap((b) => (b.scene ? [b.scene] : []));
      expect(out.review?.playable, JSON.stringify(out.review)).toBe(true);
      expect(drawn.length).toBeGreaterThanOrEqual(3);
      for (const s of drawn) expect(actions.has(s.action)).toBe(true);
      // The analogy still ends on its closing shot (the result or the bridge).
      expect(drawn.at(-1)).toMatchObject({ action: plan.shots.at(-1)!.action, to: 1 });
      const breaks = new Set(MetaphorCatalog.byId(id)!.breaks.map((b) => b.visual));
      for (const b of out.beats) if (b.scene && breaks.has(b.scene.action)) expect(b.kind).toBe("limit");
    });
for (const file of files) {
  it(file + " shows nothing when no sentence stages the analogy", () => {
    const { ctx, lesson } = load(file);
    for (const b of lesson.beats) b.scene = null;
    expect(validate(ctx, lesson).beats.some((b) => b.scene)).toBe(false);
  });
  it(file + " never draws an action the scene does not have", () => {
    const { ctx, lesson } = load(file);
    lesson.beats[2]!.scene!.action = "explode";
    const out = validate(ctx, lesson);
    expect(out.beats.some((b) => b.scene?.action === "explode")).toBe(false);
  });
}
