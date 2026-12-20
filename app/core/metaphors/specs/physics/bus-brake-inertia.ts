import { phase, ramp, easeOut } from "../../motion";
// OpenStax UP1 §5
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "bus-brake-inertia",
  version: 1,
  tier: "I",
  source: "OpenStax UP1 §5",
  titleKey: "metaphor.bus-brake-inertia.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["bus-brake-inertia"],
  triggers: {
    pt: ["inércia", "primeira lei de newton", "referencial não inercial"],
    en: ["inertia", "first law of motion", "non inertial frame"],
  },
  antiTriggers: { pt: ["momento de inércia", "força resultante"], en: ["moment of inertia", "net force"] },
  holds: ["Inertia during braking"],
  neverFor: ["moment of inertia,net force"],
  parts: [
    { id: "rider", labelKey: "metaphor.bus-brake-inertia.rider.thing", standsFor: "Inertia" },
    { id: "bus", labelKey: "metaphor.bus-brake-inertia.bus.thing", standsFor: "Frame" },
  ],
  mapping: [
    {
      thingKey: "metaphor.bus-brake-inertia.rider.thing",
      conceptKey: "metaphor.bus-brake-inertia.rider.concept",
      param: null,
    },
    {
      thingKey: "metaphor.bus-brake-inertia.bus.thing",
      conceptKey: "metaphor.bus-brake-inertia.bus.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "The bus stops while the passenger continues.",
      cardKey: "metaphor.bus-brake-inertia.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Apparent force in a moving frame.",
      cardKey: "metaphor.bus-brake-inertia.breaks.bound-2.card",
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
