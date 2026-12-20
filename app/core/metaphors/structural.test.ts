import { expect, it } from "vitest";
import { MetaphorCatalog } from "./catalog";
import { molecularAngle } from "../illustrations/molecule";
import { initial } from "./spec";
import { review, validBeat } from "./metaphorLesson";
import { moment } from "./metaphorScript";

const id = "balloons-vsepr";
const question = "Explica a geometria molecular do NH₃.";
const work = "Dos 109,5° ideais do tetraedro passa-se a ≈ 107° no NH₃.";
function check(
  id: string,
  questionText: string,
  work: string,
  symbols: Record<string, string[]> = {},
  variant?: string,
) {
  return review(
    { questionText, work, language: "pt", metaphors: [{ id, version: MetaphorCatalog.version }] },
    {
      id,
      variant,
      bindings: Object.entries(symbols).flatMap(([param, names]) =>
        names.map((symbol) => ({ param, symbol, value: null, unit: null })),
      ),
    },
  );
}
function scene(action: string, values: Record<string, number>) {
  return {
    kind: "analogy",
    say: "",
    show: [],
    scene: { action, part: null, set: Object.entries(values).map(([param, value]) => ({ param, value })) },
  };
}
it("derives the initial domain counts from the selected molecule", () => {
  const s = MetaphorCatalog.byId(id)!;
  for (const [formula, bonding, lone] of [
    ["NH3", 3, 1],
    ["H2O", 2, 2],
    ["CH4", 4, 0],
    ["CO2", 2, 0],
    ["BF3", 3, 0],
    ["AX5", 5, 0],
    ["AX6", 6, 0],
  ] as const) {
    expect(initial(s, formula).values, formula).toMatchObject({ bonding, lone });
  }
});
it("checks all cited angles, including the inclusive one-degree boundaries", () => {
  for (const solution of [
    work,
    "109.5° then 106°",
    "108° e 109,5°",
    "109,5° e 107° no NH₃, 104,5° na H₂O",
    "Sem valor angular.",
  ]) {
    const info = check(id, question, solution);
    expect(info.level, solution).toBe("R0");
    expect(info.state?.values).toMatchObject({ angle: 107, bonding: 3, lone: 1 });
  }
  const rejected = check(id, question, "105,9° e 109,5°");
  expect(rejected.level).toBe("R1");
  expect(validBeat(rejected, scene("inflate", { lone: 1 }), 1).scene).toBeNull();
});
it("retains consistent structural sets without numeric bindings and rejects mismatches", () => {
  const info = check(id, question, "107°");
  expect(info.declaration.bindings).toEqual([]);
  for (const beat of [scene("addLonePair", { lone: 1 }), scene("showAngle", { bonding: 3, lone: 1 })]) {
    const kept = validBeat(info, beat, 1);
    expect(kept.scene).toEqual(beat.scene);
    expect(moment(info, kept, null)?.state.values).toMatchObject({ bonding: 3, lone: 1, angle: 107 });
  }
  const invalidCases: Record<string, number>[] = [
    { lone: 2 },
    { bonding: 2, lone: 1 },
    { lone: 1.5 },
    { angle: 107 },
    { unknown: 1 },
  ];
  for (const invalid of invalidCases) {
    expect(validBeat(info, scene("inflate", invalid), 1).scene).toBeNull();
  }
});
it("checks the p subshell rather than the first electron count", () => {
  const info = check("orbital-hotel", "O oxigénio tem 8 eletrões.", "Configuração 1s² 2s² 2p⁴.");
  expect(info.level).toBe("R0");
  expect(validBeat(info, scene("fill", { electrons: 4 }), 1).scene).toBeTruthy();
  expect(validBeat(info, scene("fill", { electrons: 2 }), 1).scene).toBeNull();
  expect(check("orbital-hotel", "8 eletrões", "1s² 2s²").level).toBe("R1");
});
it("keeps the metrical count and refuses ambiguous counts", () => {
  const info = check("drumbeat-meter", "Conta as sílabas.", "12 sílabas gramaticais e 10 sílabas métricas.");
  expect(info.state?.values.n).toBe(10);
  expect(validBeat(info, scene("beat", { n: 12 }), 1).scene).toBeNull();
  expect(check("drumbeat-meter", "Conta.", "7 sílabas ou 8 sílabas").level).toBe("R1");
});
it("checks the actual layer count and the order despite earlier mentions", () => {
  const info = check("newspaper-pile-strata", "Compara A, B e C.", "A camada C é recente. Ordem A → B → C.", {
    items: ["A", "B", "C"],
  });
  expect(info.level).toBe("R0");
  expect(validBeat(info, scene("stack", { items: 3 }), 1).scene).toBeTruthy();
  expect(validBeat(info, scene("stack", { items: 5 }), 1).scene).toBeNull();
  expect(check("newspaper-pile-strata", "A B C", "C → B → A", { items: ["A", "B", "C"] }).level).toBe("R1");
});
it("checks all expected offspring labels even when counts precede them", () => {
  const info = check("card-decks-meiosis", "Aa × Aa", "4 combinações, 1 AA, 2 Aa e 1 aa.", { items: ["Aa", "Aa"] });
  expect(info.level).toBe("R0");
  expect(validBeat(info, scene("deal", { items: 2 }), 1).scene).toBeTruthy();
  expect(check("card-decks-meiosis", "Aa × Aa", "4 combinações, AA e Aa.", { items: ["Aa", "Aa"] }).level).toBe("R1");
});
it("draws the reference angle between two bond directions in every variant", () => {
  const spec = MetaphorCatalog.byId(id)!;
  for (const formula of spec.variants) {
    const state = initial(spec, formula);
    const arc = spec.build(state).parts.find((p) => p.id === "angleArc")!.primitive;
    if (arc.kind !== "tube") throw new Error("Missing bond arc");
    expect(molecularAngle(arc.path[0], arc.path.at(-1)!), formula).toBeCloseTo(state.values.angle, 5);
  }
});
it("shows three bonding pairs and one lone pair for ammonia", () => {
  const spec = MetaphorCatalog.byId(id)!;
  const state = initial(spec, "NH3");
  const parts = spec.simulate(state, "showAngle", 3).parts;
  expect(Object.keys(parts).filter((k) => k.startsWith("balloon") && parts[k].presence)).toHaveLength(3);
  expect(Object.keys(parts).filter((k) => k.startsWith("loneBalloon") && parts[k].presence)).toHaveLength(1);
});
