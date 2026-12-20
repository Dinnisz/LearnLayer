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
  source: "OpenStax Chemistry 2e §6",
  titleKey: "metaphor.orbital-hotel.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["orbital-hotel"],
  triggers: {
    pt: ["configuração eletrónica", "regra de hund", "princípio de pauli", "aufbau"],
    en: ["electron configuration", "hund", "pauli exclusion", "aufbau"],
  },
  antiTriggers: { pt: ["orbitais moleculares"], en: ["molecular orbitals"] },
  holds: ["Pauli and Hund rules"],
  neverFor: ["molecular orbitals"],
  parts: [
    { id: "guests", labelKey: "metaphor.orbital-hotel.guests.thing", standsFor: "Electrons" },
    { id: "rooms", labelKey: "metaphor.orbital-hotel.rooms.thing", standsFor: "Orbitals" },
  ],
  mapping: [
    {
      thingKey: "metaphor.orbital-hotel.guests.thing",
      conceptKey: "metaphor.orbital-hotel.guests.concept",
      param: null,
    },
    { thingKey: "metaphor.orbital-hotel.rooms.thing", conceptKey: "metaphor.orbital-hotel.rooms.concept", param: null },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Chromium and copper are exceptions.",
      cardKey: "metaphor.orbital-hotel.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Orbitals are states not rooms.", cardKey: "metaphor.orbital-hotel.breaks.bound-2.card" },
    { id: "bound-3", text: "Ions lose 4s before 3d.", cardKey: "metaphor.orbital-hotel.breaks.bound-3.card" },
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
