// OpenStax UP2 §15
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "gears-transformer",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["gears-transformer"],
  triggers: { pt: ["transformador", "espiras do secundário"], en: ["transformer", "secondary turns"] },
  antiTriggers: { pt: ["motor"], en: ["motor"] },
  holds: ["Ideal transformer"],
  neverFor: ["motor"],
  parts: [
    { id: "drive", standsFor: "Primary" },
    { id: "driven", standsFor: "Secondary" },
  ],
  mapping: [
    {
      part: "drive",
      param: "Vp",
    },
    {
      part: "driven",
      param: "Vs",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "A transformer requires changing flux.",
    },
    { id: "bound-2", text: "Real transformers lose power." },
  ],
  variants: ["standard"],
  actions: [{ id: "turn", shows: "turn", sets: ["Np", "Ns", "Vp", "Ip"], seconds: 3 }],
  params: {
    Np: param("count", "", "Np", 50, 1, 1e30, false),
    Ns: param("count", "", "Ns", 100, 1, 1e30, false),
    Vp: param("voltage", "V", "Vp", 12, 0, 1e30, false),
    Ip: param("current", "A", "Ip", 2, 0, 1e30, false),
    Vs: param("voltage", "V", "Vs", 0, 0, 1e30, true),
    Is: param("current", "A", "Is", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ Vs: (v.Vp * v.Ns) / v.Np, Is: (v.Ip * v.Np) / v.Ns }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("drive", "gear", -1.21, 0, 0, 1, 6 * u),
      p("driven", "gear", 0.9, 0, 0, 1.79, (-6 * u * v.Np) / v.Ns + 0.26),
    ];
  }),
});
