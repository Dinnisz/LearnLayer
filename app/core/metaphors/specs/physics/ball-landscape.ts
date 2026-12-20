import { ramp, pulse } from "../../motion";
// OpenStax UP1 §8
import { SafeFormula } from "../../../illustrations/solid";
import { surfaceDifferential } from "../../../illustrations/surfaceAnalysis";
export function criticalPoint(profile: string, x: number, y: number) {
  const f = SafeFormula.make(profile, ["x", "y"]);
  return f ? surfaceDifferential(f, x, y) : null;
}
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "ball-landscape",
  version: 1,
  tier: "Q",
  source: "OpenStax UP1 §8",
  titleKey: "metaphor.ball-landscape.title",
  areas: ["math", "physicsChemistry", "physics"],
  concepts: ["energy-conservation", "stable-equilibrium", "critical-points", "saddle", "gradient-descent"],
  triggers: {
    pt: [
      "energia mecânica",
      "energia potencial",
      "sem atrito",
      "ponto de sela",
      "equilíbrio estável",
      "descida pelo gradiente",
    ],
    en: ["mechanical energy", "potential energy", "saddle point", "gradient descent"],
  },
  antiTriggers: { pt: ["órbita", "lagrange"], en: ["orbit", "lagrange"] },
  holds: ["Energy and critical points"],
  neverFor: ["orbit,lagrange"],
  parts: [
    { id: "puck", labelKey: "metaphor.ball-landscape.puck.thing", standsFor: "Speed" },
    { id: "landscape", labelKey: "metaphor.ball-landscape.landscape.thing", standsFor: "Potential" },
    { id: "speedBar", labelKey: "metaphor.ball-landscape.speedBar.thing", standsFor: "Kinetic energy" },
    { id: "heightBar", labelKey: "metaphor.ball-landscape.heightBar.thing", standsFor: "Potential energy" },
    { id: "valley", labelKey: "metaphor.ball-landscape.valley.thing", standsFor: "Minimum" },
    { id: "peak", labelKey: "metaphor.ball-landscape.peak.thing", standsFor: "Maximum" },
    { id: "saddle", labelKey: "metaphor.ball-landscape.saddle.thing", standsFor: "Saddle" },
    { id: "gradientArrow", labelKey: "metaphor.ball-landscape.gradientArrow.thing", standsFor: "Descent" },
  ],
  mapping: [
    {
      thingKey: "metaphor.ball-landscape.puck.thing",
      conceptKey: "metaphor.ball-landscape.puck.concept",
      param: "speed",
    },
    {
      thingKey: "metaphor.ball-landscape.landscape.thing",
      conceptKey: "metaphor.ball-landscape.landscape.concept",
      param: null,
    },
    {
      thingKey: "metaphor.ball-landscape.speedBar.thing",
      conceptKey: "metaphor.ball-landscape.speedBar.concept",
      param: "kinetic",
    },
    {
      thingKey: "metaphor.ball-landscape.heightBar.thing",
      conceptKey: "metaphor.ball-landscape.heightBar.concept",
      param: "potential",
    },
    {
      thingKey: "metaphor.ball-landscape.valley.thing",
      conceptKey: "metaphor.ball-landscape.valley.concept",
      param: null,
    },
    { thingKey: "metaphor.ball-landscape.peak.thing", conceptKey: "metaphor.ball-landscape.peak.concept", param: null },
    {
      thingKey: "metaphor.ball-landscape.saddle.thing",
      conceptKey: "metaphor.ball-landscape.saddle.concept",
      param: null,
    },
    {
      thingKey: "metaphor.ball-landscape.gradientArrow.thing",
      conceptKey: "metaphor.ball-landscape.gradientArrow.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "rolling-energy",
      text: "Rolling stores rotational energy",
      cardKey: "metaphor.ball-landscape.breaks.rolling-energy.card",
    },
    {
      id: "descent-no-inertia",
      text: "Gradient descent has no inertia",
      cardKey: "metaphor.ball-landscape.breaks.descent-no-inertia.card",
    },
    {
      id: "height-is-not-units",
      text: "Function values need not be metres",
      cardKey: "metaphor.ball-landscape.breaks.height-is-not-units.card",
    },
  ],
  variants: ["energy1d", "extrema1d", "surface2d", "descent2d"],
  actions: [
    {
      id: "release",
      camera: { focus: "puck", dolly: 0.085, orbit: 5 },
      shows: "release",
      sets: ["h0", "h", "g", "mass", "friction", "x0", "y0"],
      seconds: 3,
    },
    {
      id: "markCritical",
      camera: { focus: "puck", dolly: 0.085, orbit: 5 },
      shows: "mark critical",
      sets: ["h0", "h", "g", "mass", "friction", "x0", "y0"],
      seconds: 3,
    },
    {
      id: "nudge",
      camera: { focus: "puck", dolly: 0.085, orbit: 5 },
      shows: "nudge",
      sets: ["h0", "h", "g", "mass", "friction", "x0", "y0"],
      seconds: 3,
    },
    {
      id: "descend",
      camera: { focus: "puck", dolly: 0.085, orbit: 5 },
      shows: "descend",
      sets: ["h0", "h", "g", "mass", "friction", "x0", "y0"],
      seconds: 3,
    },
    {
      id: "showEnergyBars",
      camera: { focus: "puck", dolly: 0.085, orbit: 5 },
      shows: "show energy bars",
      sets: ["h0", "h", "g", "mass", "friction", "x0", "y0"],
      seconds: 3,
    },
  ],
  params: {
    h0: param("length", "m", "h0", 2, 0, 1e30, false),
    h: param("length", "m", "h", 0, 0, 1e30, false),
    g: param("dimensionless", "m/s²", "g", 9.81, 0.001, 1e30, false),
    mass: param("dimensionless", "kg", "m", 1, 0.00001, 1e30, false),
    friction: param("dimensionless", "", "friction", 0, 0, 1, false),
    x0: param("dimensionless", "", "x0", 1, -10, 10, false),
    y0: param("dimensionless", "", "y0", 0, -10, 10, false),
    speed: param("speed", "m/s", "v", 0, 0, 1e30, true),
    kinetic: param("energy", "J", "Ec", 0, 0, 1e30, true),
    potential: param("energy", "J", "Ep", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const kinetic = v.mass * v.g * (v.h0 - v.h) * (1 - (v.friction ?? 0));
    return {
      speed: Math.sqrt(2 * v.g * (v.h0 - v.h) * (1 - (v.friction ?? 0))),
      kinetic,
      potential: v.mass * v.g * v.h,
    };
  },
  ...compose((state, a, u) => {
    const mode = state.variant;
    const saddle = mode === "surface2d",
      desc = mode === "descent2d" || a === "descend",
      peak = mode === "extrema1d",
      x = peak
        ? 0.94 * u ** 2
        : a === "nudge" && u < 1
          ? 0.23 * pulse(u, 0.05, 0.79)
          : desc
            ? -((1 - u) ** 2)
            : -Math.cos((u * pi) / 2),
      height = (x: number, z: number) => (peak ? 1 - x * x : x * x) + (saddle ? -z * z : desc ? z * z * 0.4 : 0) - 0.5;
    const z = desc ? x * 0.6 : 0,
      ratio = x * x;
    return [
      p("puck", "disc", x * 2 - 0.55, height(x, z) + 0.065, z, 0.36),
      p("landscape", "landscape", -0.55, 0, 0, [2, 1, 1.3], 0, true, {
        look: "structure",
        heights: seq(25, (i) => seq(25, (j) => height(j / 12 - 1, i / 12 - 1))),
      }),
      p("heightBar", "block", 1.94, ratio - 0.7, 0, [0.22, ratio * 1.72 + 0.01, 0.22]),
      p("speedBar", "block", 2.4, 0.3 - ratio, 0, [0.22, (1 - ratio) * 1.72 + 0.01, 0.22]),
      p(
        saddle ? "saddle" : peak ? "peak" : "valley",
        "anchor",
        -0.55,
        height(0, 0) + 0.03,
        0,
        0.51,
        [pi / 2, 0, 0],
        a === "markCritical" ? ramp(u, 0.18, 0.48) : a === "nudge" ? ramp(u, 0, 0.12) : 0,
      ),
      p("gradientArrow", "arrow", -0.91, 0.54, 0, 0.57, -0.46, desc ? ramp(u, 0, 0.12) : 0),
    ];
  }),
});
