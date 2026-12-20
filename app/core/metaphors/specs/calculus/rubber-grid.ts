import { ramp } from "../../motion";
// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import type { Point } from "../../types";
import { jacobianAt } from "../../../illustrations/animated/jacobian";
export default spec({
  id: "rubber-grid",
  version: 1,
  tier: "Q",
  source: "OpenStax Calculus 1–3",
  titleKey: "metaphor.rubber-grid.title",
  areas: ["math", "calculus"],
  concepts: ["rubber-grid"],
  triggers: {
    pt: ["jacobiano", "mudança de variáveis", "determinante da transformação"],
    en: ["jacobian", "change of variables", "area scale"],
  },
  antiTriggers: { pt: ["matriz não quadrada"], en: ["non square"] },
  holds: ["Jacobian area scale"],
  neverFor: ["non square"],
  parts: [
    { id: "grid", labelKey: "metaphor.rubber-grid.grid.thing", standsFor: "Area scale" },
    { id: "patch", labelKey: "metaphor.rubber-grid.patch.thing", standsFor: "Determinant" },
  ],
  mapping: [
    { thingKey: "metaphor.rubber-grid.grid.thing", conceptKey: "metaphor.rubber-grid.grid.concept", param: "factor" },
    { thingKey: "metaphor.rubber-grid.patch.thing", conceptKey: "metaphor.rubber-grid.patch.concept", param: "J" },
  ],
  breaks: [
    { id: "bound-1", text: "Jacobians act locally.", cardKey: "metaphor.rubber-grid.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Negative determinants reverse orientation.",
      cardKey: "metaphor.rubber-grid.breaks.bound-2.card",
    },
    { id: "bound-3", text: "Folds may destroy injectivity.", cardKey: "metaphor.rubber-grid.breaks.bound-3.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "stretch", shows: "stretch", sets: ["a", "b", "c", "d"], seconds: 3 }],
  params: {
    a: param("dimensionless", "", "a", 2, -10, 1e30, false),
    b: param("dimensionless", "", "b", 0.5, -10, 1e30, false),
    c: param("dimensionless", "", "c", 0, -10, 1e30, false),
    d: param("dimensionless", "", "d", 1.5, -10, 1e30, false),
    J: param("dimensionless", "", "J", -1e16, -1e16, 1e30, true),
    factor: param("dimensionless", "", "factor", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const J = jacobianAt((x, y) => ({ x: v.a * x + v.b * y, y: v.c * x + v.d * y }), 0, 0)?.determinant ?? NaN;
    return { J, factor: Math.abs(J) };
  },
  ...compose((state, _a, u) => {
    const v = state.values;
    const point = (x: number, y: number): Point => [
      x + u * ((v.a - 1) * x + v.b * y),
      y + u * (v.c * x + (v.d - 1) * y),
      0,
    ];
    return [
      ...seq(7, (i) =>
        seq(2, (j) => {
          const q = (i - 3) / 3,
            from = j ? point(q, -1) : point(-1, q),
            to = j ? point(q, 1) : point(1, q),
            dx = to[0] - from[0],
            dy = to[1] - from[1];
          return p(
            "grid." + i + "." + j,
            "block",
            (from[0] + to[0]) / 2,
            (from[1] + to[1]) / 2,
            0,
            [Math.hypot(dx, dy) / 1.34, 0.026, 0.026],
            Math.atan2(dy, dx),
          );
        }),
      ).flat(),
      ...seq(4, (i) => {
        const corners = [point(0, 0), point(1 / 3, 0), point(1 / 3, 1 / 3), point(0, 1 / 3)];
        const a = corners[i],
          b = corners[(i + 1) % 4];
        return p(
          "patch.cue" + i,
          "block",
          (a[0] + b[0]) / 2,
          (a[1] + b[1]) / 2,
          0.06,
          [Math.hypot(a[0] - b[0], a[1] - b[1]) / 1.34, 0.04, 0.04],
          Math.atan2(b[1] - a[1], b[0] - a[0]),
          1 - ramp(u, 0.88, 1),
          { focused: true },
        );
      }),
      p("patch", "anchor", 0, 0, 0.04, 0.32),
    ];
  }),
});
