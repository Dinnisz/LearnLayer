// What the live lessons of 2026-12-22 taught (every scene played with a real reply): each case is one that reached the
// student wrong, or did not reach them at all.
import { describe, expect, it } from "vitest";
import type { MascotLesson } from "../lesson/mascotLesson";
import { LessonIdea } from "../lesson/lessonIdea";
import { validate } from "./metaphorLesson";
import { MetaphorCatalog } from "./catalog";
import { MetaphorSelector } from "./selection";
import { confirmedBySolution, contradicts, example, firstSpeed } from "./invariants";
import { mentions } from "./narration";
import { score } from "./score";
import { initial } from "./spec";

const spec = (id: string) => MetaphorCatalog.byId(id)!;

/** A reply that stages `id` on its own score, with the values the model bound. */
function staged(id: string, bindings: { symbol: string; param: string; value: number; unit: string }[]): MascotLesson {
  const s = spec(id);
  const beats = score(id)!.shots.map((shot) => ({
    kind: "analogy" as const,
    say: "Uma frase da analogia.",
    show: [],
    scene: { action: shot.action, part: s.parts[0]!.id, from: shot.from, to: shot.to, set: [] },
  }));
  return {
    angle: "",
    mistake: null,
    beats,
    summary: { say: "O resultado é este.", key: null },
    analogy: { id, variant: s.variants[0]!, why: "", bindings, breaks: s.breaks[0]!.id },
  } as unknown as MascotLesson;
}
const play = (
  id: string,
  question: string,
  work: string | null,
  bindings: Parameters<typeof staged>[1],
  idea = false,
) =>
  validate(
    {
      questionText: question,
      work,
      language: "pt",
      metaphors: [{ id, version: MetaphorCatalog.version }],
      ...(idea ? { ideaOnly: true } : {}),
    } as unknown as Parameters<typeof validate>[0],
    staged(id, bindings),
  );

const cannon = "Um canhão de 500 kg dispara um projétil de 5 kg a 200 m/s. Qual é a velocidade de recuo do canhão?";
const masses = [
  { symbol: "m1", param: "m1", value: 500, unit: "kg" },
  { symbol: "m2", param: "m2", value: 5, unit: "kg" },
  { symbol: "v", param: "v", value: 200, unit: "m/s" },
];

describe("a result the solution does not confirm", () => {
  it("reads the speed given as the second body's when the solution says so", () => {
    const { review } = play("ice-skaters-push", cannon, "O canhão recua a 2 m/s, em sentido oposto.", masses);
    expect(review?.level).toBe("R0");
    expect(review?.state?.values.v).toBeCloseTo(2);
    expect(review?.state?.readouts.v2).toBe("-200 m/s");
    const s = spec("ice-skaters-push");
    expect(firstSpeed(s, "push", { m1: 50, m2: 75, v: 3 }, "v2 = 2 m/s")).toBeNull();
  });
  it("shows the idea without numbers when no result is in the solution", () => {
    const { review } = play("ice-skaters-push", cannon, "O recuo calcula-se pelo momento linear.", masses);
    expect(review).toMatchObject({ level: "R1", reason: "Other result", playable: true });
    expect(review?.state?.readouts).toEqual({});
    expect(review?.declaration.bindings).toEqual([]);
  });
  it("accepts another power of ten and exact values, never a number of the statement in another unit", () => {
    expect(confirmedBySolution({ x: 0.45 }, "x = 45 cm")).toBe(true);
    expect(confirmedBySolution({ x: Math.sqrt(3) / 2 }, "sen 60° = √3/2")).toBe(true);
    expect(confirmedBySolution({ x: 1.6 }, "t = 8/5")).toBe(true);
    expect(confirmedBySolution({ x: 7 }, "x = 9")).toBe(false);
    expect(confirmedBySolution({ v2: -20_000 }, "o projétil sai a 200 m/s", [200])).toBe(false);
  });
});

describe("a scene whose own example must not mislead", () => {
  it("refuses a molecule or an occupancy that is not the exercise's", () => {
    for (const id of ["balloons-vsepr", "orbital-hotel"]) expect(contradicts(spec(id), "Idea only", ""), id).toBe(true);
    expect(contradicts(spec("water-circuit"), "Missing voltage", "")).toBe(false);
    expect(contradicts(spec("water-circuit"), "Topology mismatch", "")).toBe(true);
  });
  it("refuses a dial that only rises for a speed that falls", () => {
    const dial = spec("speedometer-odometer");
    expect(contradicts(dial, "Unconfirmed model", "v(t) = 3t²")).toBe(false);
    expect(contradicts(dial, "Unconfirmed model", "v(t) = 4t − t²")).toBe(true);
  });
  it("draws the big wheel first for a transformer that lowers the voltage", () => {
    const gears = spec("gears-transformer");
    const own = { Np: gears.params.Np!.default, Ns: gears.params.Ns!.default };
    expect(example(gears, "A tensão passa de 230 V para 12 V.", {})).toEqual({ Np: own.Ns, Ns: own.Np });
    expect(example(gears, "A tensão passa de 12 V para 230 V.", {})).toEqual({});
    expect(example(gears, "Tem Np = 100 e Ns = 50.", {})).toEqual({ Np: own.Ns, Ns: own.Np });
    expect(example(gears, "", { Np: 2000, Ns: 100 })).toEqual({ Np: 2000, Ns: 100 });
    const sizes = (Np: number, Ns: number) => {
      const { parts } = gears.simulate(initial(gears, "standard", { Np, Ns }), "turn", 1);
      return JSON.stringify([parts.drive!.scale, parts.driven!.scale]);
    };
    expect(sizes(2000, 100)).not.toBe(sizes(100, 2000));
    expect(JSON.parse(sizes(2000, 100))).toEqual((JSON.parse(sizes(100, 2000)) as unknown[]).reverse());
  });
});

describe("an analogy asked aloud before the solution is on screen", () => {
  it("plays the idea with no value, calculation or closing", () => {
    const lesson = LessonIdea.kept(play("ice-skaters-push", cannon, null, masses, true));
    expect(lesson.review).toMatchObject({ level: "R1", playable: true });
    expect(lesson.review?.state?.readouts).toEqual({});
    expect(lesson.beats.length).toBeGreaterThanOrEqual(5);
    expect(lesson.beats.every((beat) => !beat.calc)).toBe(true);
    expect(lesson.summary).toBeNull();
  });
  it("still moves the queue, whose operations are not confirmed", () => {
    const state = play("restaurant-queue", "O que é uma fila?", null, [], true).review!.state!;
    const slot = (u: number) => JSON.stringify(spec("restaurant-queue").simulate(state, "replayOps", 3 * u).parts);
    expect(state.idea).toBe(true);
    expect(new Set([0, 0.1, 0.3, 0.5, 0.9].map(slot)).size).toBe(5);
  });
  it("leaves the voice to answer when the picture would be the answer", () => {
    const lesson = LessonIdea.kept(play("balloons-vsepr", "Qual é a geometria do NH3?", null, [], true));
    expect(lesson.beats).toEqual([]);
    const sandwich = play("sandwich-limiting", "Qual é o reagente limitante?", null, [], true);
    expect(LessonIdea.kept(sandwich).beats).toEqual([]);
  });
});

describe("questions never used to write the triggers", () => {
  it.each([
    ["ice-skaters-push", cannon],
    ["dominoes-induction", "Prove por indução matemática que 1 + 3 + ... + (2n − 1) = n²."],
    [
      "gears-transformer",
      "Um transformador tem 2000 espiras no primário e 100 no secundário. Calcule a tensão de saída.",
    ],
    ["half-cake-series", "Calcule a soma da série geométrica de primeiro termo 1/3 e razão 1/3."],
  ])("%s", (id, question) => {
    expect(MetaphorSelector.candidates({ question })[0]?.id).toBe(id);
  });
});

it("lights whole words only, with their accents when the name is short", () => {
  expect(mentions("Fica no fim da fila.", [{ key: "knot", label: "nó" }])).toEqual([]);
  expect(mentions("Presos pelo mesmo nó.", [{ key: "knot", label: "nó" }])).toHaveLength(1);
  expect(mentions("Soma a parte.", [], [{ key: "a", symbol: "a" }])).toEqual([]);
});
