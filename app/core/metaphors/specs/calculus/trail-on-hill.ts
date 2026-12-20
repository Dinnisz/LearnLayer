// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "trail-on-hill",
  version: 1,
  tier: "Q",
  source: "OpenStax Calculus 1–3",
  titleKey: "metaphor.trail-on-hill.title",
  areas: ["math", "calculus"],
  concepts: ["trail-on-hill"],
  triggers: {
    pt: ["multiplicadores de lagrange", "extremos condicionados", "otimização com restrição"],
    en: ["lagrange multipliers", "constrained extrema"],
  },
  antiTriggers: { pt: ["sem restrição"], en: ["unconstrained"] },
  holds: ["Lagrange multipliers"],
  neverFor: ["unconstrained"],
  parts: [
    { id: "peak", labelKey: "metaphor.trail-on-hill.peak.thing", standsFor: "Multiplier" },
    { id: "trail", labelKey: "metaphor.trail-on-hill.trail.thing", standsFor: "Constraint" },
    { id: "mountain", labelKey: "metaphor.trail-on-hill.mountain.thing", standsFor: "Objective" },
  ],
  mapping: [
    {
      thingKey: "metaphor.trail-on-hill.peak.thing",
      conceptKey: "metaphor.trail-on-hill.peak.concept",
      param: "lambda",
    },
    { thingKey: "metaphor.trail-on-hill.trail.thing", conceptKey: "metaphor.trail-on-hill.trail.concept", param: "c" },
    {
      thingKey: "metaphor.trail-on-hill.mountain.thing",
      conceptKey: "metaphor.trail-on-hill.mountain.concept",
      param: "value",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Compare all critical values.", cardKey: "metaphor.trail-on-hill.breaks.bound-1.card" },
    { id: "bound-2", text: "Endpoints may be extrema.", cardKey: "metaphor.trail-on-hill.breaks.bound-2.card" },
    {
      id: "bound-3",
      text: "Requires a nonzero constraint gradient.",
      cardKey: "metaphor.trail-on-hill.breaks.bound-3.card",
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
