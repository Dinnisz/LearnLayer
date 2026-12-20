import { ramp, pulse } from "../../motion";
// OpenStax UP3 §6.2
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "vending-machine-photoelectric",
  version: 1,
  tier: "Q",
  source: "OpenStax UP3 §6.2",
  titleKey: "metaphor.vending-machine-photoelectric.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["vending-machine-photoelectric"],
  triggers: {
    pt: ["efeito fotoelétrico", "energia de remoção", "função trabalho"],
    en: ["photoelectric", "work function"],
  },
  antiTriggers: { pt: ["compton"], en: ["compton"] },
  holds: ["Photoelectric threshold"],
  neverFor: ["compton"],
  parts: [
    { id: "token", labelKey: "metaphor.vending-machine-photoelectric.token.thing", standsFor: "Photon" },
    { id: "machine", labelKey: "metaphor.vending-machine-photoelectric.machine.thing", standsFor: "Work function" },
    { id: "sweet", labelKey: "metaphor.vending-machine-photoelectric.sweet.thing", standsFor: "Maximum energy" },
  ],
  mapping: [
    {
      thingKey: "metaphor.vending-machine-photoelectric.token.thing",
      conceptKey: "metaphor.vending-machine-photoelectric.token.concept",
      param: "f",
    },
    {
      thingKey: "metaphor.vending-machine-photoelectric.machine.thing",
      conceptKey: "metaphor.vending-machine-photoelectric.machine.concept",
      param: "W",
    },
    {
      thingKey: "metaphor.vending-machine-photoelectric.sweet.thing",
      conceptKey: "metaphor.vending-machine-photoelectric.sweet.concept",
      param: "kinetic",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Each photon is absorbed whole.",
      cardKey: "metaphor.vending-machine-photoelectric.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Energy losses reduce the actual kinetic energy.",
      cardKey: "metaphor.vending-machine-photoelectric.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "insert", shows: "insert", sets: ["f", "W"], seconds: 3 }],
  params: {
    f: param("rate", "Hz", "f", 8e14, 0, 1e30, false),
    W: param("energy", "eV", "W", 2, 0, 1e30, false),
    kinetic: param("energy", "eV", "Ec", 0, 0, 1e30, true),
    threshold: param("rate", "Hz", "f0", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ kinetic: Math.max(0, 4.135667696e-15 * v.f - v.W), threshold: v.W / 4.135667696e-15 }),
  ...compose((state, _a, u) => {
    const v = state.values,
      ok = v.f >= v.threshold,
      entry = ramp(u, 0.04, 0.49);
    return [
      p(
        "token",
        "coin",
        -2.1 + 1.57 * entry - (ok ? 0 : 1.35 * pulse(u, 0.47, 1)),
        0.58 - (ok ? 0 : 1.16 * pulse(u, 0.47, 1)),
        0.78,
        0.56,
      ),
      p("machine", "block", 0.47, 0, 0, [1.41, 2.49, 1.1]),
      p("machine.slot", "block", 0.45, 0.65, 0.67, [0.76, 0.08, 0.04], 0, true, { look: "shade" }),
      p("sweet", "sphere", 0.53, -0.82, 1.52 * ramp(u, 0.51, 0.95), 0.38, 0, ok ? ramp(u, 0.48, 0.6) : 0, {
        label: u < 1 ? v.kinetic.toPrecision(3) + " eV" : undefined,
      }),
    ];
  }),
});
