import { ramp } from "../../motion";
// OpenStax UP1 §11
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "spinning-skater",
  version: 1,
  tier: "Q",
  source: "OpenStax UP1 §11",
  titleKey: "metaphor.spinning-skater.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["spinning-skater"],
  triggers: { pt: ["momento angular", "momento de inércia"], en: ["angular momentum", "moment of inertia"] },
  antiTriggers: { pt: ["precessão"], en: ["precession"] },
  holds: ["Angular momentum"],
  neverFor: ["precession"],
  parts: [
    { id: "body", labelKey: "metaphor.spinning-skater.body.thing", standsFor: "Angular speed" },
    { id: "arms", labelKey: "metaphor.spinning-skater.arms.thing", standsFor: "Inertia" },
    { id: "track", labelKey: "metaphor.spinning-skater.track.thing", standsFor: "Angular momentum" },
  ],
  mapping: [
    {
      thingKey: "metaphor.spinning-skater.body.thing",
      conceptKey: "metaphor.spinning-skater.body.concept",
      param: "omega2",
    },
    {
      thingKey: "metaphor.spinning-skater.arms.thing",
      conceptKey: "metaphor.spinning-skater.arms.concept",
      param: "I2",
    },
    {
      thingKey: "metaphor.spinning-skater.track.thing",
      conceptKey: "metaphor.spinning-skater.track.concept",
      param: "L",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Pulling the arms in requires work.",
      cardKey: "metaphor.spinning-skater.breaks.bound-1.card",
    },
    { id: "bound-2", text: "The body changes shape.", cardKey: "metaphor.spinning-skater.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "pullIn", shows: "pull in", sets: ["I1", "I2", "omega1"], seconds: 3 }],
  params: {
    I1: param("dimensionless", "kg·m²", "I1", 4, 1e-9, 1e30, false),
    I2: param("dimensionless", "kg·m²", "I2", 2, 1e-9, 1e30, false),
    omega1: param("dimensionless", "rad/s", "ω1", 2, 0, 1e30, false),
    omega2: param("dimensionless", "rad/s", "ω2", 0, 0, 1e30, true),
    L: param("dimensionless", "kg·m²/s", "L", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ omega2: (v.I1 * v.omega1) / v.I2, L: v.I1 * v.omega1 }),
  ...compose((state, _a, _u, u) => {
    const v = state.values;
    const angle = u * (v.omega1 + (v.omega2 * u) / 2);
    return [
      p("body", "skater", 0, 0.25, 0, 1.57, [0, angle, 0]),
      p("arms", "block", 0, 0.72, 0, [1.95 - ramp(u, 0, 0.77), 0.15, 0.15], [0, angle, 0]),
      p("track", "disc", 0, -1.15, 0, [2.26, 0.5, 2.26]),
    ];
  }),
});
