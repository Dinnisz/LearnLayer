// OpenStax UP2 §15
import { ramp } from "../../motion";
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "gears-transformer",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["gears-transformer"],
  triggers: {
    pt: ["transformador", "espiras do secundário", "espiras", "primário e secundário", "tensão no secundário"],
    en: ["transformer", "secondary turns", "turns", "secondary voltage"],
  },
  antiTriggers: { pt: ["motor"], en: ["motor"] },
  holds: [
    "Ideal transformer",
    "speed is the current: the wheel with more teeth turns slower and has less current but MORE voltage",
  ],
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
  actions: [
    { id: "turn", shows: "turn", sets: ["Np", "Ns", "Vp", "Ip"], seconds: 3 },
    {
      id: "stepDown",
      phases: [0, 0.3, 1],
      shows: "swap the coils (step-down): the small gear spins faster, less voltage and more current",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {
    Np: param("count", "", "Np", 50, 1, 1e30, false),
    Ns: param("count", "", "Ns", 100, 1, 1e30, false),
    Vp: param("voltage", "V", "Vp", 12, 0, 1e30, false),
    Ip: param("current", "A", "Ip", 2, 0, 1e30, false),
    Vs: param("voltage", "V", "Vs", 0, 0, 1e30, true),
    Is: param("current", "A", "Is", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ Vs: (v.Vp * v.Ns) / v.Np, Is: (v.Ip * v.Np) / v.Ns }),
  ...compose(
    (state, action, raw) => {
      const v = state.values;
      // stepDown: the turns swap (Np ↔ Ns). The gears trade sizes first, then the driven one turns Np/Ns times as fast,
      // as Is = Ip Np / Ns does with the turns swapped.
      // The coil with more turns is the bigger gear.
      const down = action === "stepDown",
        traded = down ? ramp(raw, 0, 0.3) : 0,
        swap = v.Np > v.Ns ? 1 - traded : traded,
        u = down ? ramp(raw, 0.3, 1) : raw,
        ratio = down ? v.Ns / v.Np : v.Np / v.Ns,
        big = 1.79,
        gap = -1.21 + 0.31 * swap;
      return [
        p("drive", "gear", gap, 0, 0, 1 + (big - 1) * swap, 6 * u),
        p("driven", "gear", 0.9 + 0.31 * swap, 0, 0, big - (big - 1) * swap, -6 * u * ratio + 0.26),
      ];
    },
    () => ({ yaw: -0.12, pitch: 0.27 }),
  ),
});
