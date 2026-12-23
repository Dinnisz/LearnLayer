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

  areas: ["math"],
  concepts: ["galton-board"],
  triggers: {
    pt: [
      "distribuição binomial",
      "ensaios de bernoulli",
      "tábua de galton",
      "binomial",
      "moeda equilibrada",
      "exatamente vezes",
      "lança-se uma moeda",
      "provas repetidas",
      "sucessos",
      "responde ao acaso",
      "verdadeiro ou falso",
      "probabilidade de acertar",
    ],
    en: [
      "binomial distribution",
      "bernoulli trials",
      "galton board",
      "binomial",
      "fair coin",
      "successes",
      "coin is tossed",
      "true or false",
      "guesses",
    ],
  },
  antiTriggers: { pt: ["teste de hipóteses"], en: ["hypothesis test"] },
  holds: ["Binomial distribution"],
  neverFor: ["hypothesis test"],
  parts: [
    { id: "bead", standsFor: "Probability" },
    { id: "pegs", standsFor: "Trials" },
    { id: "bins", standsFor: "Mean" },
  ],
  mapping: [
    {
      part: "bead",
      param: "probability",
    },
    { part: "pegs", param: "n" },
    { part: "bins", param: "mean" },
  ],
  breaks: [
    { id: "bound-1", text: "Real collisions may be dependent." },
    {
      id: "bound-2",
      text: "The normal distribution is an approximation.",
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
  ...compose(
    (state, _a, u) => {
      const v = state.values;
      // One row of pegs per trial, on a board of the same size: 3 to 8 rows can still be counted.
      const rows = Math.min(8, Math.max(3, Math.round(v.n))),
        tight = Math.min(1.15, 6 / rows);
      return [
        // It zigzags down to the column the question asks about.
        p(
          "bead",
          "sphere",
          0.33 * Math.sin(rows * pi * u) + (Math.min(rows, v.k) - rows / 2) * 0.69 * tight * u,
          1.81 - 2.37 * u + 0.14 * pulse((u * rows) % 1),
          0,
          0.21,
        ),
        ...seq(rows, (i) =>
          seq(i + 1, (j) =>
            p("pegs." + i + "." + j, "sphere", (j - i * 0.5) * 0.69 * tight, 1.39 - i * 0.38 * tight, 0, 0.125 * tight),
          ),
        ).flat(),
        ...seq(rows + 1, (i) => {
          const h =
            binomial(rows, i, v.p) *
            2.75 *
            (_a ? stagger(Math.abs(i - rows / 2), rows / 2 + 1, ramp(u, 0.37, 1), 0.47) : 1);
          return p("bins." + i, "block", (i - rows / 2) * 0.69 * tight, -1.69 + h / 2, 0, [
            0.46 * tight,
            h * 0.87,
            0.41,
          ]);
        }),
      ];
    },
    () => ({ yaw: 0, pitch: 0.27 }),
  ),
});
