import { ramp, pulse } from "../../motion";
// OpenStax UP2 §14
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "flywheel-inductor",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["flywheel-inductor"],
  triggers: {
    pt: [
      "indutância",
      "circuito rl",
      "autoindução",
      "bobina",
      "indutor",
      "energia armazenada no campo magnético",
      "circuitos rl",
    ],
    en: ["inductance", "rl circuit", "inductor", "coil"],
  },
  antiTriggers: { pt: ["condensador"], en: ["capacitor"] },
  holds: ["Inductance and RL circuits"],
  neverFor: ["capacitor"],
  parts: [
    { id: "rotor", standsFor: "Inductance" },
    { id: "torque", standsFor: "Voltage" },
    { id: "axis", standsFor: "Time constant" },
  ],
  mapping: [
    {
      part: "rotor",
      param: "L",
    },
    {
      part: "torque",
      param: "voltage",
    },
    {
      part: "axis",
      param: "tau",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Energy resides in a magnetic field.",
    },
    { id: "bound-2", text: "Mutual induction omitted." },
  ],
  variants: ["standard"],
  actions: [{ id: "spinUp", shows: "spin up", sets: ["L", "R", "rate", "I"], seconds: 3 }],
  params: {
    L: param("dimensionless", "H", "L", 2, 0, 1e30, false),
    R: param("resistance", "Ω", "R", 4, 1e-8, 1e30, false),
    rate: param("dimensionless", "A/s", "dI/dt", 3, -1e20, 1e30, false),
    I: param("current", "A", "I", 2, 0, 1e30, false),
    voltage: param("voltage", "V", "V", -1e30, -1e30, 1e30, true),
    tau: param("time", "s", "τ", 0, 0, 1e30, true),
    energy: param("energy", "J", "E", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ voltage: v.L * v.rate, tau: v.L / v.R, energy: 0.5 * v.L * v.I ** 2 }),
  ...compose((_state, _a, u) => {
    return [
      p("rotor", "wheel", 0, 0, 0, 1.78, 7 * u * u),
      p("axis", "disc", 0, 0, 0, [0.28, 8, 0.28], [pi / 2, 0, 0]),
      p("torque", "curved", 0, 0, 0.35, 1.27, 2 * ramp(u, 0, 0.56), 1 - 0.91 * pulse(u, 0.48, 1)),
    ];
  }),
});
