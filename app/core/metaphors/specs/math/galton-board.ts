import { stagger, ramp, pulse } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
export function binomial(n: number, k: number, p: number) {
  if (k > n) return 0;
  let ways = 1;
  for (let i = 1; i <= k; i++) ways *= (n + 1 - i) / i;
  return ways * p ** k * (1 - p) ** (n - k);
}
export default spec({
  id: "galton-board",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.galton-board.title",
  areas: ["math"],
  concepts: ["galton-board"],
  triggers: {
    pt: ["distribuição binomial", "ensaios de bernoulli", "tábua de galton"],
    en: ["binomial distribution", "bernoulli trials", "galton board"],
  },
  antiTriggers: { pt: ["teste de hipóteses"], en: ["hypothesis test"] },
  holds: ["Binomial distribution"],
  neverFor: ["hypothesis test"],
  parts: [
    { id: "bead", labelKey: "metaphor.galton-board.bead.thing", standsFor: "Probability" },
    { id: "pegs", labelKey: "metaphor.galton-board.pegs.thing", standsFor: "Trials" },
    { id: "bins", labelKey: "metaphor.galton-board.bins.thing", standsFor: "Mean" },
  ],
  mapping: [
    {
      thingKey: "metaphor.galton-board.bead.thing",
      conceptKey: "metaphor.galton-board.bead.concept",
      param: "probability",
    },
    { thingKey: "metaphor.galton-board.pegs.thing", conceptKey: "metaphor.galton-board.pegs.concept", param: "n" },
    { thingKey: "metaphor.galton-board.bins.thing", conceptKey: "metaphor.galton-board.bins.concept", param: "mean" },
  ],
  breaks: [
    { id: "bound-1", text: "Real collisions may be dependent.", cardKey: "metaphor.galton-board.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "The normal distribution is an approximation.",
      cardKey: "metaphor.galton-board.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "drop", shows: "drop", sets: ["n", "p", "k"], seconds: 3 }],
  params: {
    n: param("count", "", "n", 6, 1, 100, false),
    p: param("dimensionless", "", "p", 0.5, 0, 1, false),
    k: param("count", "", "k", 3, 0, 100, false),
    probability: param("dimensionless", "", "probability", 0, 0, 1, true),
    mean: param("dimensionless", "", "mean", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ mean: v.n * v.p, probability: binomial(v.n, v.k, v.p) }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("bead", "sphere", 0.33 * Math.sin(6 * pi * u), 1.81 - 2.37 * u + 0.14 * pulse((u * 6) % 1), 0, 0.21),
      ...seq(6, (i) =>
        seq(i + 1, (j) => p("pegs." + i + "." + j, "sphere", (j - i * 0.5) * 0.69, 1.39 - i * 0.38, 0, 0.125)),
      ).flat(),
      ...seq(7, (i) => {
        const h = binomial(6, i, v.p) * 2.75 * (_a ? stagger(Math.abs(i - 3), 4, ramp(u, 0.37, 1), 0.47) : 1);
        return p("bins." + i, "block", (i - 3) * 0.69, -1.69 + h / 2, 0, [0.46, h * 0.87, 0.41]);
      }),
    ];
  }),
});
