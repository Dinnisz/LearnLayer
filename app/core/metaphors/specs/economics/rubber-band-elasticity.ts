import { phase, spring, pulse } from "../../motion";
// OpenStax Principles of Economics 3e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { clamp } from "../../spec";

export default spec({
  id: "rubber-band-elasticity",
  version: 1,
  tier: "Q",
  source: "OpenStax Principles of Economics 3e",
  titleKey: "metaphor.rubber-band-elasticity.title",
  areas: ["other", "economics"],
  concepts: ["rubber-band-elasticity"],
  triggers: { pt: ["elasticidade preço", "elasticidade da procura"], en: ["price elasticity", "elasticity of demand"] },
  antiTriggers: { pt: ["cruzada"], en: ["cross elasticity"] },
  holds: ["Midpoint price elasticity"],
  neverFor: ["cross elasticity"],
  parts: [
    { id: "band", labelKey: "metaphor.rubber-band-elasticity.band.thing", standsFor: "Elasticity" },
    { id: "ends", labelKey: "metaphor.rubber-band-elasticity.ends.thing", standsFor: "Price" },
  ],
  mapping: [
    {
      thingKey: "metaphor.rubber-band-elasticity.band.thing",
      conceptKey: "metaphor.rubber-band-elasticity.band.concept",
      param: "elasticity",
    },
    {
      thingKey: "metaphor.rubber-band-elasticity.ends.thing",
      conceptKey: "metaphor.rubber-band-elasticity.ends.concept",
      param: "p2",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Elasticity varies along a linear demand curve.",
      cardKey: "metaphor.rubber-band-elasticity.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Demand elasticity is often quoted in absolute value.",
      cardKey: "metaphor.rubber-band-elasticity.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "stretch", shows: "stretch", sets: ["p1", "p2", "q1", "q2"], seconds: 3 }],
  params: {
    p1: param("dimensionless", "€", "p1", 4, 1e-8, 1e30, false),
    p2: param("dimensionless", "€", "p2", 6, 1e-8, 1e30, false),
    q1: param("dimensionless", "", "q1", 100, 0, 1e30, false),
    q2: param("dimensionless", "", "q2", 60, 0, 1e30, false),
    elasticity: param("dimensionless", "", "elasticity", -1e20, -1e20, 1e30, true),
  },
  calculate: (v, _mode) => ({ elasticity: (v.q2 - v.q1) / (v.q2 + v.q1) / ((v.p2 - v.p1) / (v.p1 + v.p2)) }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const x = 1 + spring(phase(u, 0.08, 1)) * clamp(Math.abs(v.elasticity), 0.2, 1.49);
    const thin = Math.sqrt(1.2 / (0.2 + x));
    return [
      ...seq(2, (i) =>
        p("ends.cue" + i, "arrow", (i ? 1 : -1) * 1.95, 0.58, 0, 0.52, i ? 0 : Math.PI, pulse(u, 0, 0.83), {
          focused: true,
        }),
      ),
      // A stretched band narrows and its strands thin as it lengthens: it reads as elastic, not as a ring.
      p("band", "band", 0, 0, 0, [x, 0.61 * thin, thin]),
      ...seq(2, (i) => p("ends." + i, "sphere", i ? x : -x, 0, 0, 0.31)),
    ];
  }),
});
