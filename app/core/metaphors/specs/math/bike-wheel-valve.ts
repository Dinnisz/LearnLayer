import { ramp } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "bike-wheel-valve",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.bike-wheel-valve.title",
  areas: ["math"],
  concepts: ["bike-wheel-valve"],
  triggers: {
    pt: ["círculo trigonométrico", "radiano", "seno de um ângulo", "cosseno"],
    en: ["unit circle", "radians", "sine", "cosine"],
  },
  antiTriggers: { pt: ["identidades trigonométricas"], en: ["trigonometric identities"] },
  holds: ["Unit circle and radians"],
  neverFor: ["trigonometric identities"],
  parts: [
    { id: "valve", labelKey: "metaphor.bike-wheel-valve.valve.thing", standsFor: "Angle" },
    { id: "vertical", labelKey: "metaphor.bike-wheel-valve.vertical.thing", standsFor: "Sine" },
    { id: "horizontal", labelKey: "metaphor.bike-wheel-valve.horizontal.thing", standsFor: "Cosine" },
    { id: "wheel", labelKey: "metaphor.bike-wheel-valve.wheel.thing", standsFor: "Circle" },
  ],
  mapping: [
    {
      thingKey: "metaphor.bike-wheel-valve.valve.thing",
      conceptKey: "metaphor.bike-wheel-valve.valve.concept",
      param: "angle",
    },
    {
      thingKey: "metaphor.bike-wheel-valve.vertical.thing",
      conceptKey: "metaphor.bike-wheel-valve.vertical.concept",
      param: "sine",
    },
    {
      thingKey: "metaphor.bike-wheel-valve.horizontal.thing",
      conceptKey: "metaphor.bike-wheel-valve.horizontal.concept",
      param: "cosine",
    },
    {
      thingKey: "metaphor.bike-wheel-valve.wheel.thing",
      conceptKey: "metaphor.bike-wheel-valve.wheel.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "A rolling wheel traces a cycloid.",
      cardKey: "metaphor.bike-wheel-valve.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Tangent requires another line.", cardKey: "metaphor.bike-wheel-valve.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [
    { id: "turn", camera: { focus: "valve", dolly: 0.085, orbit: 5 }, shows: "turn", sets: ["angle"], seconds: 3 },
  ],
  params: {
    angle: param("angle", "°", "θ", 53, -3600, 3600, false),
    sine: param("dimensionless", "", "sine", -1, -1, 1, true),
    cosine: param("dimensionless", "", "cosine", -1, -1, 1, true),
  },
  calculate: (v, _mode) => ({ sine: Math.sin((v.angle * pi) / 180), cosine: Math.cos((v.angle * pi) / 180) }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const t = (u * v.angle * pi) / 180,
      x = 1.52 * Math.cos(t),
      y = 1.52 * Math.sin(t);
    return [
      p("valve.cueTrace", "angle", 0, 0, -0.2, 1, 0, ramp(u, 0, 0.1) * (1 - ramp(u, 0.91, 1)), {
        draw: u,
        path: Array.from({ length: 61 }, (_, i) => [-1.95 + i * 0.065, 1.52 * Math.sin((i * v.angle * pi) / 10800), 0]),
        focused: true,
      }),
      p("wheel", "wheel", 0, 0, 0, 1.8, t),
      p("valve", "sphere", x, y, 0.23, 0.25),
      p("vertical", "block", x, y / 2, 0.2, [0.045, Math.abs(y) / 1.15, 0.04]),
      p("horizontal", "block", x / 2, 0, 0.2, [Math.abs(x) / 1.34, 0.045, 0.04]),
    ];
  }),
});
