import { stagger } from "../../motion";
// OpenStax Chemistry 2e §6
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { orbitalArrows } from "../../../illustrations/animated/kinds";
export default spec({
  id: "orbital-hotel",
  version: 1,
  tier: "E",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["orbital-hotel"],
  triggers: {
    pt: [
      "configuração eletrónica",
      "regra de hund",
      "princípio de pauli",
      "aufbau",
      "configurações eletrónicas",
      "eletrões desemparelhados",
      "estado fundamental",
      "orbitais",
      "subnível p",
    ],
    en: ["electron configuration", "hund", "pauli exclusion", "aufbau", "unpaired electrons"],
  },
  antiTriggers: { pt: ["orbitais moleculares"], en: ["molecular orbitals"] },
  holds: ["Pauli and Hund rules"],
  neverFor: ["molecular orbitals"],
  parts: [
    { id: "guests", standsFor: "Electrons" },
    { id: "rooms", standsFor: "Orbitals" },
  ],
  mapping: [
    {
      part: "guests",
      param: null,
    },
    { part: "rooms", param: null },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Chromium and copper are exceptions.",
    },
    { id: "bound-2", text: "Orbitals are states not rooms." },
    { id: "bound-3", text: "Ions lose 4s before 3d." },
  ],
  variants: ["subshellP"],
  actions: [{ id: "fill", shows: "fill", sets: ["electrons"], seconds: 3 }],
  params: { electrons: param("count", "", "electrons", 4, 1, 6, false) },
  calculate: (_v, _mode) => ({}),
  ...compose((state, _a, u) => {
    const v = state.values;
    const electrons = v.electrons;
    return [
      ...seq(3, (i) => p("rooms." + i, "room", (i - 1) * 1.61, 0, 0, 0.89)),
      ...seq(6, (i) => {
        const box = i % 3,
          spin = orbitalArrows({ n: 2, kind: "p", electrons }, box)[Math.floor(i / 3)];
        return p(
          "guests." + i,
          "arrow",
          (box - 1) * 1.61 + (i >= 3 ? 0.22 : -0.22),
          0.12 + 0.92 * (_a ? 1 - stagger(i, electrons, u, 0.79) : 0),
          0.1,
          0.62,
          spin === "↑" ? pi / 2 : -pi / 2,
          spin ? stagger(i, electrons, u, 0.79) : 0,
        );
      }),
    ];
  }),
});
