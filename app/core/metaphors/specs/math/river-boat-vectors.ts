import { ramp } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "river-boat-vectors",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.river-boat-vectors.title",
  areas: ["math"],
  concepts: ["river-boat-vectors"],
  triggers: {
    pt: ["soma de vetores", "velocidade relativa", "regra do paralelogramo"],
    en: ["vector addition", "relative velocity", "parallelogram rule"],
  },
  antiTriggers: { pt: ["produto vetorial"], en: ["cross product"] },
  holds: ["Vector addition"],
  neverFor: ["cross product"],
  parts: [
    { id: "boat", labelKey: "metaphor.river-boat-vectors.boat.thing", standsFor: "Resultant" },
    { id: "river", labelKey: "metaphor.river-boat-vectors.river.thing", standsFor: "Current" },
    { id: "motor", labelKey: "metaphor.river-boat-vectors.motor.thing", standsFor: "Component" },
  ],
  mapping: [
    {
      thingKey: "metaphor.river-boat-vectors.boat.thing",
      conceptKey: "metaphor.river-boat-vectors.boat.concept",
      param: "norm",
    },
    {
      thingKey: "metaphor.river-boat-vectors.river.thing",
      conceptKey: "metaphor.river-boat-vectors.river.concept",
      param: "x",
    },
    {
      thingKey: "metaphor.river-boat-vectors.motor.thing",
      conceptKey: "metaphor.river-boat-vectors.motor.concept",
      param: "y",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Velocity is not a trajectory.",
      cardKey: "metaphor.river-boat-vectors.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Free vectors may be translated.",
      cardKey: "metaphor.river-boat-vectors.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "cross", phases: [0, 0.22, 0.31, 0.41, 0.69, 1], shows: "cross", sets: ["x", "y"], seconds: 3 }],
  params: {
    x: param("speed", "m/s", "vx", 3, -1e6, 1e30, false),
    y: param("speed", "m/s", "vy", 4, -1e6, 1e30, false),
    norm: param("speed", "m/s", "v", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ norm: Math.hypot(v.x, v.y) }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const x = ((ramp(u, 0.4, 1) - 0.5) * 3 * v.x) / (v.norm || 1),
      z = ((ramp(u, 0.4, 1) - 0.5) * 2.7 * v.y) / (v.norm || 1);
    return [
      p("river", "river", 0, -0.45, 0, [2.45, 1.23, 2.06]),
      p("boat", "disc", x, -0.29, z, [0.48, 1.62, 0.87]),
      p("boat.sail", "block", x, 0.28, z, [0.06, 0.84, 0.83]),
      p("motor", "arrow", x, 0.18, z + 0.84, 0.81, [0, -pi / 2, 0], ramp(u, 0, 0.17)),
      p("motor.cueFlow", "arrow", x + 0.5, 0.18, z, 0.73, 0, ramp(u, 0.12, 0.27) * (1 - ramp(u, 0.78, 1))),
      p(
        "motor.cueSum",
        "arrow",
        x,
        0.32,
        z,
        1.18,
        [0, -Math.atan2(v.y, v.x), 0],
        ramp(u, 0.24, 0.39) * (1 - ramp(u, 0.84, 1)),
        { focused: true },
      ),
    ];
  }),
});
