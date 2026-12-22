import { ramp } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "river-boat-vectors",
  version: 1,
  tier: "Q",

  areas: ["math", "physicsChemistry", "physics"],
  concepts: ["river-boat-vectors"],
  triggers: {
    pt: [
      "soma de vetores",
      "velocidade relativa",
      "regra do paralelogramo",
      "barco",
      "margem",
      "velocidade resultante",
      "vetores perpendiculares",
      "correnteza",
      "velocidade em relação",
    ],
    en: [
      "vector addition",
      "relative velocity",
      "parallelogram rule",
      "boat",
      "river bank",
      "resultant velocity",
      "vector sum",
    ],
  },
  antiTriggers: { pt: ["produto vetorial"], en: ["cross product"] },
  holds: ["Vector addition"],
  neverFor: ["cross product"],
  parts: [
    { id: "boat", standsFor: "Resultant" },
    { id: "river", standsFor: "Current" },
    { id: "motor", standsFor: "Component" },
  ],
  mapping: [
    {
      part: "boat",
      param: "norm",
    },
    {
      part: "river",
      param: "x",
    },
    {
      part: "motor",
      param: "y",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Velocity is not a trajectory.",
    },
    {
      id: "bound-2",
      text: "Free vectors may be translated.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "cross", phases: [0, 0.22, 0.31, 0.41, 0.69, 1], shows: "cross", sets: ["x", "y"], seconds: 3 },
    {
      id: "aimUpstream",
      phases: [0, 0.22, 0.31, 0.41, 0.69, 1],
      shows: "aim upstream so the sum points straight across: the boat lands opposite, a little slower",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {
    x: param("speed", "m/s", "vx", 3, -1e6, 1e30, false),
    y: param("speed", "m/s", "vy", 4, -1e6, 1e30, false),
    norm: param("speed", "m/s", "v", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ norm: Math.hypot(v.x, v.y) }),
  ...compose((state, action, u) => {
    const v = state.values;
    // aimUpstream: the motor (speed |vy|) points against the flow by asin(vx / vy), so the sum has no drift and its
    // size is √(vy² − vx²). With a flow faster than the motor there is no such aim, and the boat drifts as in cross.
    const aim = action === "aimUpstream" && Math.abs(v.x) < Math.abs(v.y),
      across = Math.sqrt(Math.max(0, v.y ** 2 - v.x ** 2));
    const x = aim ? 0 : ((ramp(u, 0.4, 1) - 0.5) * 3 * v.x) / (v.norm || 1),
      z = ((ramp(u, 0.4, 1) - 0.5) * 2.7 * (aim ? across : v.y)) / (aim ? across : v.norm || 1);
    const motor = aim ? -Math.atan2(v.y, -v.x) : -pi / 2,
      sum = aim ? -pi / 2 : -Math.atan2(v.y, v.x);
    return [
      p("river", "river", 0, -0.45, 0, [2.45, 1.23, 2.06]),
      p("boat", "disc", x, -0.29, z, [0.48, 1.62, 0.87]),
      p("boat.sail", "block", x, 0.28, z, [0.06, 0.84, 0.83]),
      p("motor", "arrow", x, 0.18, z + 0.84, 0.81, [0, motor, 0], ramp(u, 0, 0.17)),
      p("motor.cueFlow", "arrow", x + 0.5, 0.18, z, 0.73, 0, ramp(u, 0.12, 0.27) * (1 - ramp(u, 0.78, 1))),
      p("motor.cueSum", "arrow", x, 0.32, z, 1.18, [0, sum, 0], ramp(u, 0.24, 0.39) * (1 - ramp(u, 0.84, 1)), {
        focused: true,
      }),
    ];
  }),
});
