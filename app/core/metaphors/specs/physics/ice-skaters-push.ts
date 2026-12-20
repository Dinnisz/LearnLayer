import { ramp, pulse } from "../../motion";
// OpenStax UP1 §9
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "ice-skaters-push",
  version: 1,
  tier: "Q",
  source: "OpenStax UP1 §9",
  titleKey: "metaphor.ice-skaters-push.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["ice-skaters-push"],
  triggers: {
    pt: ["momento linear", "quantidade de movimento", "terceira lei de newton", "colisão inelástica"],
    en: ["linear momentum", "newton third law", "inelastic collision"],
  },
  antiTriggers: { pt: ["foguetão"], en: ["rocket"] },
  holds: ["Linear momentum"],
  neverFor: ["rocket"],
  parts: [
    { id: "left", labelKey: "metaphor.ice-skaters-push.left.thing", standsFor: "Mass" },
    { id: "right", labelKey: "metaphor.ice-skaters-push.right.thing", standsFor: "Final velocity" },
    { id: "ice", labelKey: "metaphor.ice-skaters-push.ice.thing", standsFor: "Isolated system" },
  ],
  mapping: [
    {
      thingKey: "metaphor.ice-skaters-push.left.thing",
      conceptKey: "metaphor.ice-skaters-push.left.concept",
      param: "m1",
    },
    {
      thingKey: "metaphor.ice-skaters-push.right.thing",
      conceptKey: "metaphor.ice-skaters-push.right.concept",
      param: "v2",
    },
    {
      thingKey: "metaphor.ice-skaters-push.ice.thing",
      conceptKey: "metaphor.ice-skaters-push.ice.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Ice has friction.", cardKey: "metaphor.ice-skaters-push.breaks.bound-1.card" },
    { id: "bound-2", text: "Kinetic energy can decrease.", cardKey: "metaphor.ice-skaters-push.breaks.bound-2.card" },
  ],
  variants: ["push", "collision"],
  actions: [{ id: "push", shows: "push", sets: ["m1", "m2", "v"], seconds: 3 }],
  params: {
    m1: param("dimensionless", "kg", "m1", 2, 1e-9, 1e30, false),
    m2: param("dimensionless", "kg", "m2", 3, 1e-9, 1e30, false),
    v: param("speed", "m/s", "v1", 3, -1e10, 1e30, false),
    v2: param("speed", "m/s", "v2", -1e20, -1e20, 1e30, true),
  },
  calculate: (v, mode) => ({ v2: mode === "collision" ? (v.m1 * v.v) / (v.m1 + v.m2) : (-v.m1 * v.v) / v.m2 }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const mode = state.variant;
    const hit = mode === "collision",
      d = hit ? Math.max(0, 1 - 2 * u) : ramp(u, 0.14, 1),
      shift = hit ? Math.max(0, 2 * u - 1) : 0;
    return [
      p("left", "skater", -0.48 - 1.6 * d + shift, 0, 0, 1, -0.15 * pulse(u, 0, 0.29)),
      p("right", "skater", 0.48 + shift + (hit ? 0 : 1.6 * d * Math.min(1, v.m1 / v.m2)), 0, 0, 1, [
        0,
        pi,
        0.15 * pulse(u, 0, 0.29),
      ]),
      p("ice", "block", 0, -0.9, 0, [4, 0.07, 1.6], 0, true, { look: "faint" }),
    ];
  }),
});
