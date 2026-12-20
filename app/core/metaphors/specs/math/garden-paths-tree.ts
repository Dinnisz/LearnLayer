// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "garden-paths-tree",
  version: 1,
  tier: "E",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.garden-paths-tree.title",
  areas: ["math", "math"],
  concepts: ["garden-paths-tree"],
  triggers: {
    pt: ["árvore de probabilidades", "diagrama em árvore", "princípio multiplicativo"],
    en: ["probability tree", "tree diagram", "counting principle"],
  },
  antiTriggers: { pt: ["distribuição contínua"], en: ["continuous distribution"] },
  holds: ["Probability trees"],
  neverFor: ["continuous distribution"],
  parts: [
    { id: "path", labelKey: "metaphor.garden-paths-tree.path.thing", standsFor: "Events" },
    { id: "walker", labelKey: "metaphor.garden-paths-tree.walker.thing", standsFor: "Outcome" },
  ],
  mapping: [
    {
      thingKey: "metaphor.garden-paths-tree.path.thing",
      conceptKey: "metaphor.garden-paths-tree.path.concept",
      param: null,
    },
    {
      thingKey: "metaphor.garden-paths-tree.walker.thing",
      conceptKey: "metaphor.garden-paths-tree.walker.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Chance selects each outcome.", cardKey: "metaphor.garden-paths-tree.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Conditional probabilities can change at each branch.",
      cardKey: "metaphor.garden-paths-tree.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "follow", shows: "follow", sets: ["first", "second"], seconds: 3 }],
  params: {
    first: param("dimensionless", "", "first", 0.6, 0, 1, false),
    second: param("dimensionless", "", "second", 0.5, 0, 1, false),
    probability: param("dimensionless", "", "probability", 0, 0, 1, true),
  },
  calculate: (v, _mode) => ({ probability: v.first * v.second }),
  ...compose((_state, _a, u) => {
    return [
      ...seq(2, (i) => p("path." + i, "block", -1.39, i ? 0.53 : -0.53, 0, [1.42, 0.14, 0.4], i ? 0.59 : -0.59)),
      ...seq(4, (i) =>
        p("path.branch" + i, "block", 0.65, (i - 1.5) * 0.96, 0, [1.98, 0.12, 0.4], i % 2 ? 0.38 : -0.38),
      ),
      p("walker", "sphere", -2.18 + u * 4.12, 1.6 * u, 0.24, 0.31),
    ];
  }),
});
