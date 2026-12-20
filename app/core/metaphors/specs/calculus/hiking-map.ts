import { ramp } from "../../motion";
// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { Params } from "../../../illustrations/animated/figureCanvas";
import { differentialData } from "../../../illustrations/animated/differential";
export default spec({
  id: "hiking-map",
  version: 1,
  tier: "Q",
  source: "OpenStax Calculus 1–3",
  titleKey: "metaphor.hiking-map.title",
  areas: ["math", "calculus", "physicsChemistry"],
  concepts: ["hiking-map"],
  triggers: {
    pt: ["curvas de nível", "derivada direcional", "gradiente", "equipotenciais", "potencial elétrico"],
    en: ["contour lines", "directional derivative", "gradient", "equipotential", "electric potential"],
  },
  antiTriggers: { pt: ["integral de superfície"], en: ["surface integral"] },
  holds: ["Gradient and directional derivatives"],
  neverFor: ["surface integral"],
  parts: [
    { id: "walker", labelKey: "metaphor.hiking-map.walker.thing", standsFor: "Directional derivative" },
    { id: "hill", labelKey: "metaphor.hiking-map.hill.thing", standsFor: "Value" },
    { id: "map", labelKey: "metaphor.hiking-map.map.thing", standsFor: "Contours" },
    { id: "direction", labelKey: "metaphor.hiking-map.direction.thing", standsFor: "Gradient" },
  ],
  mapping: [
    {
      thingKey: "metaphor.hiking-map.walker.thing",
      conceptKey: "metaphor.hiking-map.walker.concept",
      param: "directional",
    },
    { thingKey: "metaphor.hiking-map.hill.thing", conceptKey: "metaphor.hiking-map.hill.concept", param: "height" },
    { thingKey: "metaphor.hiking-map.map.thing", conceptKey: "metaphor.hiking-map.map.concept", param: null },
    {
      thingKey: "metaphor.hiking-map.direction.thing",
      conceptKey: "metaphor.hiking-map.direction.concept",
      param: "norm",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Height is figurative.", cardKey: "metaphor.hiking-map.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "The gradient belongs in the map plane.",
      cardKey: "metaphor.hiking-map.breaks.bound-2.card",
    },
    {
      id: "bound-3",
      text: "Negative charges accelerate towards higher potential.",
      cardKey: "metaphor.hiking-map.breaks.bound-3.card",
    },
  ],
  variants: ["gradient", "potential"],
  actions: [
    {
      id: "climb",
      camera: { focus: "walker", dolly: 0.085, orbit: 5 },
      shows: "climb",
      sets: ["x", "y", "angle"],
      seconds: 3,
    },
  ],
  params: {
    x: param("dimensionless", "", "x", 0.5, -2, 2, false),
    y: param("dimensionless", "", "y", 0.5, -2, 2, false),
    angle: param("angle", "°", "θ", 30, -360, 360, false),
    directional: param("dimensionless", "", "directional", -1e10, -1e10, 1e30, true),
    norm: param("dimensionless", "", "norm", 0, 0, 1e30, true),
    height: param("dimensionless", "", "height", -1e10, -1e10, 1e30, true),
  },
  calculate: (v, _mode) => {
    const d = differentialData(
      new Params({ type: "gradient", params: { f: "1-x^2-y^2", x: v.x, y: v.y, angle: v.angle } }),
    );
    return {
      directional: d?.derivative ?? NaN,
      norm: d ? Math.hypot(d.grad.x, d.grad.y) : NaN,
      height: d?.value ?? NaN,
    };
  },
  ...compose((state, _a, u) => {
    const mode = state.variant;
    const x = 1 - ramp(u, 0.12, 1) * 0.77;
    return [
      p("hill", "landscape", 0, 0, 0, [1.78, 1, 1.78], 0, true, {
        heights: seq(21, (i) => seq(21, (j) => 0.69 - 0.69 * ((i / 10 - 1) ** 2 + (j / 10 - 1) ** 2))),
        look: "structure",
      }),
      p("walker", mode === "potential" ? "sphere" : "person", -1.78 * x, 1.19 - 0.69 * x * x, 0, 0.63, 0, true, {
        pose: "walk",
      }),
      p("map", "contours", 0, -1.13, 0, [1.87, 0.13, 1.87]),
      p("direction", "arrow", -0.91, -0.97, 0.28, 0.84, 0, ramp(u, 0, 0.21)),
    ];
  }),
});
