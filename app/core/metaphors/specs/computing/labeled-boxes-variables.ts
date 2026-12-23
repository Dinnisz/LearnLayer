import { stagger, pulse } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
export function assignments(ops: string[], u = 1) {
  const store = new Map<string, string>();
  for (const op of ops.slice(0, Math.floor(ops.length * u))) {
    const m = op.match(/^([a-z])\s*=\s*([a-z]|-?\d+)$/i);
    if (!m) return [];
    const value = store.get(m[2]) ?? m[2];
    if (!Number.isFinite(Number(value))) return [];
    store.set(m[1], value);
  }
  return Array.from(store, ([k, v]) => k + " = " + v);
}
export default spec({
  id: "labeled-boxes-variables",
  version: 1,
  tier: "E",

  areas: ["other", "computing"],
  concepts: ["labeled-boxes-variables"],
  triggers: {
    pt: [
      "atribuição",
      "variáveis",
      "passagem por referência",
      "valores finais",
      "valor da variável",
      "valor de a e de b",
      "valor final de",
      "troca os valores",
    ],
    en: ["assignment", "aliasing", "final values"],
  },
  antiTriggers: { pt: ["memória de baixo nível"], en: ["low level memory"] },
  holds: ["Assignments and aliasing"],
  neverFor: ["low level memory"],
  parts: [
    { id: "tag", standsFor: "Name" },
    { id: "box", standsFor: "Object" },
  ],
  mapping: [
    {
      part: "tag",
      param: null,
    },
    {
      part: "box",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Python names refer to objects.",
    },
    {
      id: "bound-2",
      text: "Type and storage size omitted.",
    },
  ],
  variants: ["values", "references"],
  actions: [{ id: "assign", shows: "assign", sets: ["ops"], seconds: 3 }],
  params: { ops: param("count", "", "ops", 1, 1, 8, false) },
  calculate: (_v, _mode) => ({}),
  ...compose((state, _a, u) => {
    const mode = state.variant;
    const values = assignments(state.ops ?? ["x=3", "y=x"], u);
    return [
      ...seq(2, (i) =>
        p("box." + i, "block", i ? 1.13 : -1.13, -0.29, 0, 1.14, 0, i === 0 || mode !== "references", {
          look: "structure",
          label: state.items ? values[i] : undefined,
        }),
      ),
      ...seq(2, (i) =>
        p(
          "box.cue" + i,
          "card",
          i ? 1.13 : -1.13,
          0.45 + 0.86 * stagger(i, 2, u),
          -0.13,
          0.44,
          0,
          pulse(stagger(i, 2, u)),
        ),
      ),
      ...seq(2, (i) =>
        p(
          "tag." + i,
          "card",
          i ? 1.13 - (mode === "references" ? 1.62 * u : 0) : -1.13,
          1.46 - stagger(i, 2, u) * 0.91,
          0.38,
          0.54,
        ),
      ),
    ];
  }),
});
