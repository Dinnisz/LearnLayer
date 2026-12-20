import { ramp, pulse } from "../../motion";
// OpenStax UP2 §14
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "flywheel-inductor",
  version: 1,
  tier: "Q",
  source: "OpenStax UP2 §14",
  titleKey: "metaphor.flywheel-inductor.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["flywheel-inductor"],
  triggers: { pt: ["indutância", "circuito rl", "autoindução"], en: ["inductance", "rl circuit"] },
  antiTriggers: { pt: ["condensador"], en: ["capacitor"] },
  holds: ["Inductance and RL circuits"],
  neverFor: ["capacitor"],
  parts: [
    { id: "rotor", labelKey: "metaphor.flywheel-inductor.rotor.thing", standsFor: "Inductance" },
    { id: "torque", labelKey: "metaphor.flywheel-inductor.torque.thing", standsFor: "Voltage" },
    { id: "axis", labelKey: "metaphor.flywheel-inductor.axis.thing", standsFor: "Time constant" },
  ],
  mapping: [
    {
      thingKey: "metaphor.flywheel-inductor.rotor.thing",
      conceptKey: "metaphor.flywheel-inductor.rotor.concept",
      param: "L",
    },
    {
      thingKey: "metaphor.flywheel-inductor.torque.thing",
      conceptKey: "metaphor.flywheel-inductor.torque.concept",
      param: "voltage",
    },
    {
      thingKey: "metaphor.flywheel-inductor.axis.thing",
      conceptKey: "metaphor.flywheel-inductor.axis.concept",
      param: "tau",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Energy resides in a magnetic field.",
      cardKey: "metaphor.flywheel-inductor.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Mutual induction omitted.", cardKey: "metaphor.flywheel-inductor.breaks.bound-2.card" },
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
