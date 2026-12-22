// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "trail-on-hill",
  version: 1,
  tier: "Q",

  areas: ["math", "calculus"],
  concepts: ["trail-on-hill"],
  triggers: {
    pt: [
      "multiplicadores de lagrange",
      "extremos condicionados",
      "otimização com restrição",
      "lagrange",
      "máximo de f sujeito a",
      "extremo condicionado",
    ],
    en: ["lagrange multipliers", "constrained extrema", "constrained"],
  },
  antiTriggers: { pt: ["sem restrição"], en: ["unconstrained"] },
  holds: ["Lagrange multipliers"],
  neverFor: ["unconstrained"],
  parts: [
    { id: "peak", standsFor: "Point being tried (where the multiplier condition is met)" },
    { id: "trail", standsFor: "Constraint" },
    { id: "mountain", standsFor: "Objective" },
  ],
  mapping: [
    {
      part: "peak",
      param: "lambda",
    },
    { part: "trail", param: "c" },
    {
      part: "mountain",
      param: "value",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Compare all critical values." },
    { id: "bound-2", text: "Endpoints may be extrema." },
    {
      id: "bound-3",
      text: "Requires a nonzero constraint gradient.",
    },
  ],
  variants: ["circle"],
  actions: [{ id: "follow", shows: "follow", sets: ["c", "x", "y"], seconds: 3 }],
  params: {
    c: param("dimensionless", "", "c", 1, 1e-8, 100, false),
    x: param("dimensionless", "", "x", 1, -100, 1e30, false),
    y: param("dimensionless", "", "y", 0, -100, 1e30, false),
    lambda: param("dimensionless", "", "λ", -1e20, -1e20, 1e30, true),
    value: param("dimensionless", "", "value", -1e20, -1e20, 1e30, true),
    residual: param("dimensionless", "", "residual", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const lambda = 1 / (2 * v.x);
    return { lambda, value: v.x, residual: Math.hypot(v.x * v.x + v.y * v.y - v.c, 2 * v.y * lambda) };
  },
  ...compose((_state, _a, u) => {
    const t = (1 - u) * pi;
    return [
      p("mountain", "landscape", 0, 0, 0, [1.91, 1, 1.91], 0, true, {
        heights: seq(17, () => seq(17, (j) => j / 12 - 2 / 3)),
        look: "structure",
      }),
      p("trail", "rim", 0, 0.05, 0, 1.36, [pi / 2, 0, 0.33]),
      p("peak", "anchor", 1.27 * Math.cos(t), 0.13 + 0.44 * Math.cos(t), 1.36 * Math.sin(t), 0.49),
    ];
  }),
});
