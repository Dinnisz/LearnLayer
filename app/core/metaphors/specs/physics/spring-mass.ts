// OpenStax UP1 §15
import { oscillation, springTime, ramp } from "../../motion";
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "spring-mass",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["spring-mass"],
  triggers: {
    pt: [
      "lei de hooke",
      "movimento harmónico simples",
      "constante elástica",
      "mola",
      "oscilador harmónico",
      "constante da mola",
      "oscilações",
      "oscilador",
    ],
    en: ["hooke", "simple harmonic motion", "spring constant", "harmonic motion", "oscillation"],
  },
  antiTriggers: { pt: ["não linear"], en: ["nonlinear"] },
  holds: ["Hooke and harmonic motion"],
  neverFor: ["nonlinear"],
  parts: [
    { id: "mass", standsFor: "Mass" },
    { id: "coil", standsFor: "Stiffness" },
    { id: "bench", standsFor: "Period" },
  ],
  mapping: [
    { part: "mass", param: "m" },
    { part: "coil", param: "k" },
    { part: "bench", param: "period" },
  ],
  breaks: [
    { id: "bound-1", text: "Real springs dissipate energy." },
    { id: "bound-2", text: "Linear only for small strains." },
    { id: "bound-3", text: "Spring mass omitted." },
  ],
  variants: ["standard"],
  actions: [
    { id: "release", shows: "release", sets: ["m", "k", "amplitude"], seconds: 3 },
    { id: "heavier", shows: "double the mass: it swings slower, the period grows by √2", sets: [], seconds: 4 },
  ],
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
  ...compose(
    (state, action, _u, linear) => {
      const v = state.values;
      // The exercise ends at the left turning point. Dampen around that position.
      const amplitude = Math.min(1, v.amplitude * 1.6);
      // heavier: a second block of the same mass lands first, then the swing runs at T(m)/T(2m) of the speed.
      const heavier = action === "heavier",
        u = heavier ? ramp(linear, 0.22, 1) : linear,
        rate = heavier ? Math.sqrt(v.m / (2 * v.m)) : 1;
      const x = state.readouts.period
        ? 1 + amplitude * oscillation(springTime(linear, heavier), heavier, !!state.damped)
        : 1 - amplitude + 2 * amplitude * Math.exp(-2.2 * u) * Math.cos(3 * pi * rate * u) * (1 - u * u);
      const land = ramp(linear, 0, 0.18);
      return [
        p("mass.cueExtra", "block", x, 0.72 + 1.6 * (1 - land), 0, 0.62, 0, heavier ? ramp(linear, 0, 0.06) : 0, {
          label: heavier && state.readouts.m && linear < 1 ? "Σm = " + 2 * v.m + " kg" : undefined,
        }),
        p("mass", "block", x, 0, 0, 0.81),
        p("coil", "spring", (x - 2.85) / 2, 0, 0, [(x + 1.75) / 2.14, 0.91, 0.91]),
        p("bench", "block", 0, -0.57, 0, [4, 0.16, 1.3]),
        p("bench.wall", "block", -2.44, 0.15, 0, [0.18, 1.18, 1.2]),
      ];
    },
    () => ({ yaw: -0.12, pitch: 0.3 }),
  ),
});
