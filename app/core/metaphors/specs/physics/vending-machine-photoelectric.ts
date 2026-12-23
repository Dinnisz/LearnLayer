import { ramp, pulse } from "../../motion";
// OpenStax UP3 §6.2
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "vending-machine-photoelectric",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["vending-machine-photoelectric"],
  triggers: {
    pt: [
      "efeito fotoelétrico",
      "energia de remoção",
      "função trabalho",
      "fotoelétrico",
      "eletrões ejetados",
      "eletrões emitidos",
      "por fotão",
      "metal com energia",
    ],
    en: ["photoelectric", "work function", "ejected electrons"],
  },
  antiTriggers: { pt: ["compton"], en: ["compton"] },
  holds: ["Photoelectric threshold"],
  neverFor: ["compton"],
  parts: [
    { id: "token", standsFor: "Photon" },
    { id: "machine", standsFor: "Work function" },
    { id: "sweet", standsFor: "Maximum energy" },
  ],
  mapping: [
    {
      part: "token",
      param: "f",
    },
    {
      part: "machine",
      param: "W",
    },
    {
      part: "sweet",
      param: "kinetic",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Each photon is absorbed whole.",
    },
    {
      id: "bound-2",
      text: "Energy losses reduce the actual kinetic energy.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "insert", shows: "insert", sets: ["f", "W"], seconds: 3 },
    {
      id: "lowFrequency",
      shows: "light below the threshold frequency: three coins, none accepted; more light does not help",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {
    f: param("rate", "Hz", "f", 8e14, 0, 1e30, false),
    W: param("energy", "eV", "W", 2, 0, 1e30, false),
    kinetic: param("energy", "eV", "Ec", 0, 0, 1e30, true),
    threshold: param("rate", "Hz", "f0", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ kinetic: Math.max(0, 4.135667696e-15 * v.f - v.W), threshold: v.W / 4.135667696e-15 }),
  ...compose((state, action, raw) => {
    // lowFrequency: half the threshold frequency. Each coin is too small, so it falls back out however many come.
    const low = action === "lowFrequency",
      u = low ? 0 : raw,
      v = state.values,
      ok = v.f >= v.threshold,
      entry = ramp(u, ok ? 0.2 : 0.04, ok ? 0.42 : 0.49),
      // Taken whole: the coin goes into the slot and is gone.
      taken = ok ? ramp(u, 0.51, 0.58) : 0;
    return [
      ...[0, 1, 2].map((i) => {
        const w = (raw - i * 0.27) / 0.46,
          go = ramp(w, 0.04, 0.49),
          back = ramp(w, 0.5, 0.95);
        return p(
          "token.cueLow" + i,
          "disc",
          -2.1 + 1.57 * go - 1.35 * back,
          0.58 - 1.16 * back,
          0.78,
          [0.42, 0.06, 0.42],
          [Math.PI / 2, 0, 0],
          low ? ramp(w, 0, 0.08) * (1 - ramp(w, 0.8, 1)) : 0,
        );
      }),
      p(
        "token",
        "coin",
        -2.1 + (ok ? 2.55 : 1.57) * entry - (ok ? 0 : 1.35 * pulse(u, 0.47, 1)),
        0.58 + (ok ? 0.07 * entry : -1.16 * pulse(u, 0.47, 1)),
        0.86 - 0.4 * taken,
        0.56,
        0,
        1 - taken,
      ),
      p("machine", "block", 0.47, 0, 0, [1.41, 2.49, 1.1]),
      p("machine.slot", "block", 0.45, 0.65, 0.67, [0.76, 0.08, 0.04], 0, true, { look: "shade" }),
      p("sweet", "sphere", 0.53, -0.82, 1.52 * ramp(u, 0.51, 0.95), 0.38, 0, ok ? ramp(u, 0.48, 0.6) : 0, {
        label: u < 1 ? v.kinetic.toPrecision(3) + " eV" : undefined,
      }),
    ];
  }),
});
