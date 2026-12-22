import { phase, ramp, easeOut } from "../../motion";
// OpenStax UP1 §5
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "bus-brake-inertia",
  version: 1,
  tier: "I",

  areas: ["physicsChemistry", "physics"],
  concepts: ["bus-brake-inertia"],
  triggers: {
    pt: [
      "inércia",
      "primeira lei de newton",
      "referencial não inercial",
      "lei da inércia",
      "trava bruscamente",
      "travagem",
      "projetados para a frente",
      "cinto de segurança",
      "1 lei de newton",
      "primeira lei",
    ],
    en: ["inertia", "first law of motion", "non inertial frame", "law of inertia", "brakes suddenly", "first law"],
  },
  antiTriggers: { pt: ["momento de inércia", "força resultante"], en: ["moment of inertia", "net force"] },
  holds: ["Inertia during braking"],
  neverFor: ["moment of inertia,net force"],
  parts: [
    { id: "rider", standsFor: "Inertia" },
    { id: "bus", standsFor: "Frame" },
  ],
  mapping: [
    {
      part: "rider",
      param: null,
    },
    {
      part: "bus",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "The bus stops while the passenger continues.",
    },
    {
      id: "bound-2",
      text: "Apparent force in a moving frame.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "brake", shows: "brake", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    const bus = -0.89 * (1 - easeOut(phase(u, 0, 0.54)));
    return [
      p("rider", "person", bus + 0.97 * ramp(u, 0.33, 0.92), 0, 0, 1.08, -0.41 * ramp(u, 0.38, 0.86)),
      p("bus", "block", bus, 0, 0, [3.36, 1.84, 1.32], 0, true, { look: "faint" }),
      ...seq(2, (i) => p("bus." + i, "wheel", bus + (i ? 1.32 : -1.32), -1, 0.74, 0.5, bus * 2)),
    ];
  }),
});
