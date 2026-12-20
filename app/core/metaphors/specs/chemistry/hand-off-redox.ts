import { ramp } from "../../motion";
// OpenStax Chemistry 2e §17
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "hand-off-redox",
  version: 1,
  tier: "E",
  source: "OpenStax Chemistry 2e §17",
  titleKey: "metaphor.hand-off-redox.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["hand-off-redox"],
  triggers: {
    pt: ["oxidação", "redução de um ião", "pilha galvânica", "redox", "agente oxidante"],
    en: ["oxidation", "galvanic cell", "redox", "oxidant"],
  },
  antiTriggers: { pt: ["eletrólise"], en: ["electrolysis"] },
  holds: ["Oxidation and reduction"],
  neverFor: ["electrolysis"],
  parts: [
    { id: "electron", labelKey: "metaphor.hand-off-redox.electron.thing", standsFor: "Electron" },
    { id: "donor", labelKey: "metaphor.hand-off-redox.donor.thing", standsFor: "Reducer" },
    { id: "acceptor", labelKey: "metaphor.hand-off-redox.acceptor.thing", standsFor: "Oxidant" },
    { id: "rail", labelKey: "metaphor.hand-off-redox.rail.thing", standsFor: "Wire" },
  ],
  mapping: [
    {
      thingKey: "metaphor.hand-off-redox.electron.thing",
      conceptKey: "metaphor.hand-off-redox.electron.concept",
      param: null,
    },
    {
      thingKey: "metaphor.hand-off-redox.donor.thing",
      conceptKey: "metaphor.hand-off-redox.donor.concept",
      param: null,
    },
    {
      thingKey: "metaphor.hand-off-redox.acceptor.thing",
      conceptKey: "metaphor.hand-off-redox.acceptor.concept",
      param: null,
    },
    { thingKey: "metaphor.hand-off-redox.rail.thing", conceptKey: "metaphor.hand-off-redox.rail.concept", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "Ions move in solution.", cardKey: "metaphor.hand-off-redox.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Reduction potential is not a choice.",
      cardKey: "metaphor.hand-off-redox.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [
    {
      id: "transfer",
      camera: { focus: "electron", dolly: 0.085, orbit: 5 },
      shows: "transfer",
      sets: ["donor", "acceptor"],
      seconds: 3,
    },
  ],
  params: {
    donor: param("dimensionless", "", "donor", 0, 0, 1e30, false),
    acceptor: param("dimensionless", "", "acceptor", 0, 0, 1e30, false),
  },
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("donor", "person", -1.92, 0, 0, 1.48 + 0.17 * (1 - ramp(u, 0.12, 0.43)), 0, true, { pose: "point" }),
      p("acceptor", "person", 1.92, 0, 0, 1.48 - 0.17 * (1 - ramp(u, 0.6, 0.93)), [0, pi, 0], true, { pose: "point" }),
      p("rail", "block", 0, 0.19, 0.35, [2.27, 0.09, 0.16]),
      p("electron", "sphere", -1.23 + 2.46 * u, 0.48 + 0.82 * 4 * u * (1 - u), 0.35, 0.37, 0, true, { focused: true }),
    ];
  }),
});
