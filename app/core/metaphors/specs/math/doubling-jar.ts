import { ramp, stepTime } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "doubling-jar",
  version: 1,
  tier: "Q",

  areas: ["math"],
  concepts: ["doubling-jar"],
  triggers: {
    pt: [
      "crescimento exponencial",
      "tempo de duplicação",
      "duplicar a população",
      "duplica",
      "bactérias",
      "modelo exponencial",
      "duplicação",
      "função exponencial",
    ],
    en: [
      "exponential growth",
      "doubling time",
      "doubles every",
      "population doubles",
      "bacteria",
      "exponential function",
    ],
  },
  antiTriggers: { pt: ["radioativo", "meia vida"], en: ["radioactive", "half life"] },
  holds: ["Exponential growth and logarithms"],
  neverFor: ["radioactive,half life"],
  parts: [
    { id: "colony", standsFor: "Population" },
    { id: "jar", standsFor: "Doubling time" },
  ],
  mapping: [
    { part: "colony", param: "N" },
    { part: "jar", param: "T" },
  ],
  breaks: [
    { id: "bound-1", text: "Resources limit real growth." },
    { id: "bound-2", text: "Continuous growth is smooth." },
  ],
  variants: ["standard"],
  actions: [
    { id: "double", shows: "double", sets: ["N0", "T", "t"], seconds: 3 },
    {
      id: "linear",
      shows: "beside it, add the same amount each step: linear growth falls far behind",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {
    N0: param("count", "", "N0", 2, 1, 1e30, false),
    T: param("dimensionless", "h", "T", 3, 1e-8, 1e30, false),
    t: param("dimensionless", "h", "t", 12, 0, 1e30, false),
    N: param("dimensionless", "", "N", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ N: v.N0 * 2 ** (v.t / v.T) }),
  ...compose((state, action, u) => {
    const v = state.values;
    // linear: a second column gains N0 per period, N0 (1 + t/T), while the jar doubles; both run on the same steps.
    const linear = action === "linear",
      steps = Math.ceil(v.t / v.T),
      line = v.N0 * (1 + (v.t * stepTime(u, steps)) / v.T),
      lineEnd = v.N0 * (1 + v.t / v.T);
    return [
      ...seq(18, (i) =>
        p(
          "jar.cueLine" + i,
          "sphere",
          2.05,
          -1.36 + i * 0.142,
          0,
          0.34,
          0,
          linear ? (u === 1 ? Number(i < lineEnd) : ramp(line - i, 0, 1)) : 0,
        ),
      ),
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
