import { ramp } from "../../motion";
// OpenStax Chemistry 2e §17
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "hand-off-redox",
  version: 1,
  tier: "E",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["hand-off-redox"],
  triggers: {
    pt: [
      "oxidação",
      "redução de um ião",
      "pilha galvânica",
      "redox",
      "agente oxidante",
      "oxidada",
      "espécie reduzida",
      "agente redutor",
      "oxidação-redução",
      "espécie oxidada",
      "número de oxidação",
      "perde eletrões",
      "reação de oxidação",
    ],
    en: ["oxidation", "galvanic cell", "redox", "oxidant", "oxidized", "oxidation-reduction", "reducing agent"],
  },
  antiTriggers: { pt: ["eletrólise"], en: ["electrolysis"] },
  holds: ["Oxidation and reduction"],
  neverFor: ["electrolysis"],
  parts: [
    { id: "electron", standsFor: "Electron" },
    { id: "donor", standsFor: "Reducer" },
    { id: "acceptor", standsFor: "Oxidant" },
    { id: "rail", standsFor: "Wire" },
  ],
  mapping: [
    {
      part: "electron",
      param: null,
    },
    {
      part: "donor",
      param: null,
    },
    {
      part: "acceptor",
      param: null,
    },
    { part: "rail", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "Ions move in solution." },
    {
      id: "bound-2",
      text: "Reduction potential is not a choice.",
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
      p("electron", "sphere", -1.23 + 2.46 * u, 0.48 + 0.82 * 4 * u * (1 - u), 0.35, 0.37),
    ];
  }),
});
