import { ramp } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { clamp } from "../../spec";

export default spec({
  id: "graph-sheet-moves",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.graph-sheet-moves.title",
  areas: ["math"],
  concepts: ["graph-sheet-moves"],
  triggers: {
    pt: ["transformações de gráficos", "translação do gráfico", "dilatação vertical"],
    en: ["graph transformation", "vertical stretch", "graph translation"],
  },
  antiTriggers: { pt: ["composição não linear"], en: ["nonlinear composition"] },
  holds: ["Graph transformations"],
  neverFor: ["nonlinear composition"],
  parts: [
    { id: "sheet", labelKey: "metaphor.graph-sheet-moves.sheet.thing", standsFor: "Translation" },
    { id: "grid", labelKey: "metaphor.graph-sheet-moves.grid.thing", standsFor: "Scale" },
    { id: "curve", labelKey: "metaphor.graph-sheet-moves.curve.thing", standsFor: "Ordinate" },
  ],
  mapping: [
    {
      thingKey: "metaphor.graph-sheet-moves.sheet.thing",
      conceptKey: "metaphor.graph-sheet-moves.sheet.concept",
      param: "a",
    },
    {
      thingKey: "metaphor.graph-sheet-moves.grid.thing",
      conceptKey: "metaphor.graph-sheet-moves.grid.concept",
      param: "b",
    },
    {
      thingKey: "metaphor.graph-sheet-moves.curve.thing",
      conceptKey: "metaphor.graph-sheet-moves.curve.concept",
      param: "Y",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "A rotated graph need not be a function.",
      cardKey: "metaphor.graph-sheet-moves.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "A horizontal multiplier above one compresses the graph.",
      cardKey: "metaphor.graph-sheet-moves.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "translate", shows: "translate", sets: ["k", "a", "b", "c", "x", "y"], seconds: 3 }],
  params: {
    k: param("dimensionless", "", "k", 1.2, -20, 1e30, false),
    a: param("dimensionless", "", "a", 1, -20, 1e30, false),
    b: param("dimensionless", "", "b", 1.5, -20, 1e30, false),
    c: param("dimensionless", "", "c", 1, -20, 1e30, false),
    x: param("dimensionless", "", "x", 0, -20, 1e30, false),
    y: param("dimensionless", "", "y", 0, -20, 1e30, false),
    X: param("dimensionless", "", "X", -1e10, -1e10, 1e30, true),
    Y: param("dimensionless", "", "Y", -1e10, -1e10, 1e30, true),
  },
  calculate: (v, _mode) => ({ X: v.x / v.b + v.a, Y: v.k * v.y + v.c }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const x = clamp(v.a, -1, 1) * u,
      y = clamp(v.c, -1, 1) * u;
    return [
      p("sheet", "block", x, y, 0, [1.98, 1.72, 0.035], 0, true, { look: "faint" }),
      p("curve.cueOrigin", "angle", 0, 0, 0.04, 1, 0, 1 - ramp(u, 0.84, 1), {
        path: seq(23, (i) => {
          const t = i / 11 - 1;
          return [1.4 * t, t * t - 0.52, 0];
        }),
        look: "faint",
      }),
      p("grid", "grid", 0, 0, -0.26, 1.68, [pi / 2, 0, 0]),
      ...seq(23, (i) => {
        const t = i / 11 - 1;
        return p(
          "curve." + i,
          "sphere",
          x + (1.4 * t) / (1 + u * (Math.max(0.7, Math.abs(v.b)) - 1)),
          y + (t * t - 0.52) * (1 + u * (clamp(v.k, -2, 2) - 1)),
          0.06,
          0.12,
        );
      }),
    ];
  }),
});
