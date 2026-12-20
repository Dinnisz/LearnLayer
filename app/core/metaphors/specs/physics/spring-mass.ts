// OpenStax UP1 §15
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "spring-mass",
  version: 1,
  tier: "Q",
  source: "OpenStax UP1 §15",
  titleKey: "metaphor.spring-mass.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["spring-mass"],
  triggers: {
    pt: ["lei de hooke", "movimento harmónico simples", "constante elástica", "mola"],
    en: ["hooke", "simple harmonic motion", "spring constant"],
  },
  antiTriggers: { pt: ["não linear"], en: ["nonlinear"] },
  holds: ["Hooke and harmonic motion"],
  neverFor: ["nonlinear"],
  parts: [
    { id: "mass", labelKey: "metaphor.spring-mass.mass.thing", standsFor: "Mass" },
    { id: "coil", labelKey: "metaphor.spring-mass.coil.thing", standsFor: "Stiffness" },
    { id: "bench", labelKey: "metaphor.spring-mass.bench.thing", standsFor: "Period" },
  ],
  mapping: [
    { thingKey: "metaphor.spring-mass.mass.thing", conceptKey: "metaphor.spring-mass.mass.concept", param: "m" },
    { thingKey: "metaphor.spring-mass.coil.thing", conceptKey: "metaphor.spring-mass.coil.concept", param: "k" },
    { thingKey: "metaphor.spring-mass.bench.thing", conceptKey: "metaphor.spring-mass.bench.concept", param: "period" },
  ],
  breaks: [
    { id: "bound-1", text: "Real springs dissipate energy.", cardKey: "metaphor.spring-mass.breaks.bound-1.card" },
    { id: "bound-2", text: "Linear only for small strains.", cardKey: "metaphor.spring-mass.breaks.bound-2.card" },
    { id: "bound-3", text: "Spring mass omitted.", cardKey: "metaphor.spring-mass.breaks.bound-3.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "release", shows: "release", sets: ["m", "k", "amplitude"], seconds: 3 }],
  params: {
    m: param("dimensionless", "kg", "m", 1, 1e-10, 1e30, false),
    k: param("dimensionless", "N/m", "k", 10, 1e-10, 1e30, false),
    amplitude: param("length", "m", "A", 0.5, 0, 1e30, false),
    period: param("time", "s", "T", 0, 0, 1e30, true),
    omega: param("dimensionless", "rad/s", "ω", 0, 0, 1e30, true),
    energy: param("energy", "J", "E", 0, 0, 1e30, true),
    force: param("dimensionless", "N", "F", -1e30, -1e30, 1e30, true),
  },
  calculate: (v, _mode) => ({
    period: 2 * pi * Math.sqrt(v.m / v.k),
    omega: Math.sqrt(v.k / v.m),
    energy: (v.k * v.amplitude ** 2) / 2,
    force: -v.k * v.amplitude,
  }),
  ...compose((state, _a, _u, u) => {
    const v = state.values;
    // The exercise ends at the left turning point. Dampen around that position.
    const amplitude = Math.min(1, v.amplitude * 1.6);
    const x = 1 - amplitude + 2 * amplitude * Math.exp(-2.2 * u) * Math.cos(3 * pi * u) * (1 - u * u);
    return [
      p("mass", "block", x, 0, 0, 0.81),
      p("coil", "spring", (x - 2.85) / 2, 0, 0, [(x + 1.75) / 2.14, 0.91, 0.91]),
      p("bench", "block", 0, -0.57, 0, [4, 0.16, 1.3]),
      p("bench.wall", "block", -2.44, 0.15, 0, [0.18, 1.18, 1.2]),
    ];
  }),
});
