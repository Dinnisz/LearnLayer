import { ramp, stepTime } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "doubling-jar",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.doubling-jar.title",
  areas: ["math"],
  concepts: ["doubling-jar"],
  triggers: {
    pt: ["crescimento exponencial", "tempo de duplicação", "duplicar a população"],
    en: ["exponential growth", "doubling time"],
  },
  antiTriggers: { pt: ["radioativo", "meia vida"], en: ["radioactive", "half life"] },
  holds: ["Exponential growth and logarithms"],
  neverFor: ["radioactive,half life"],
  parts: [
    { id: "colony", labelKey: "metaphor.doubling-jar.colony.thing", standsFor: "Population" },
    { id: "jar", labelKey: "metaphor.doubling-jar.jar.thing", standsFor: "Doubling time" },
  ],
  mapping: [
    { thingKey: "metaphor.doubling-jar.colony.thing", conceptKey: "metaphor.doubling-jar.colony.concept", param: "N" },
    { thingKey: "metaphor.doubling-jar.jar.thing", conceptKey: "metaphor.doubling-jar.jar.concept", param: "T" },
  ],
  breaks: [
    { id: "bound-1", text: "Resources limit real growth.", cardKey: "metaphor.doubling-jar.breaks.bound-1.card" },
    { id: "bound-2", text: "Continuous growth is smooth.", cardKey: "metaphor.doubling-jar.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "double", shows: "double", sets: ["N0", "T", "t"], seconds: 3 }],
  params: {
    N0: param("count", "", "N0", 2, 1, 1e30, false),
    T: param("dimensionless", "h", "T", 3, 1e-8, 1e30, false),
    t: param("dimensionless", "h", "t", 12, 0, 1e30, false),
    N: param("dimensionless", "", "N", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ N: v.N0 * 2 ** (v.t / v.T) }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("jar", "disc", 0, -0.17, 0, [1.68, 15, 1.68], 0, true, { look: "faint" }),
      ...seq(36, (i) =>
        p(
          "colony." + i,
          "sphere",
          0.88 * Math.sin(i * 2.39),
          -1.36 + i * 0.071,
          0.88 * Math.cos(i * 2.39),
          0.34,
          0,
          u === 1
            ? Number(i < v.N0 * 2 ** (v.t / v.T))
            : ramp(v.N0 * 2 ** ((v.t * stepTime(u, Math.ceil(v.t / v.T))) / v.T) - i, 0, 1),
        ),
      ),
    ];
  }),
});
