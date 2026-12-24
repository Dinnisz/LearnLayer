import { pulse, stepTime } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "door-walker-limit",
  version: 1,
  tier: "Q",

  areas: ["math"],
  concepts: ["door-walker-limit"],
  triggers: {
    pt: [
      "limite de uma sucessão",
      "limite de uma função",
      "limite lateral",
      "limite à esquerda",
      "limite à direita",
      "limite da sucessão",
      "limite de u",
      "sucessão convergente",
      "tende para",
      "calcula o limite",
      "lim",
    ],
    en: ["sequence limit", "limit of a function", "one sided limit", "limit of the sequence", "converges to", "limit"],
  },
  antiTriggers: { pt: ["oscilação"], en: ["oscillation"] },
  holds: ["Sequence limits"],
  neverFor: ["oscillation"],
  parts: [
    { id: "walker", standsFor: "Term" },
    { id: "door", standsFor: "Limit" },
  ],
  mapping: [
    {
      part: "walker",
      param: "term",
    },
    {
      part: "door",
      param: "limit",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "A limit concerns values not travel time.",
    },
    { id: "bound-2", text: "The point may be undefined." },
    { id: "bound-3", text: "Some limits do not exist." },
  ],
  variants: ["standard"],
  actions: [{ id: "approach", shows: "approach", sets: ["limit", "start", "n"], seconds: 3 }],
  params: {
    limit: param("dimensionless", "", "limit", 4, -1e8, 1e30, false),
    start: param("dimensionless", "", "start", 0, -1e8, 1e30, false),
    n: param("count", "", "n", 4, 1, 50, false),
    term: param("dimensionless", "", "term", -1e20, -1e20, 1e30, true),
  },
  calculate: (v, _mode) => ({ term: v.limit + (v.start - v.limit) * 2 ** -v.n }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("door", "door", 1.94, 0.28, 0, 1.41),
      p(
        "walker",
        "person",
        1.49 - 3.63 * 2 ** (-v.n * stepTime(u, v.n)),
        0.065 * pulse((u * v.n) % 1),
        0.38,
        1.16,
        0,
        true,
        { pose: "walk" },
      ),
      ...seq(5, (i) => p("walker.step" + i, "disc", 1.49 - 3.63 * 2 ** -i, -1, 0, 0.15)),
    ];
  }),
});
