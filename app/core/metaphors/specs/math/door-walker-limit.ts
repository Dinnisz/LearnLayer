import { pulse, stepTime } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "door-walker-limit",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.door-walker-limit.title",
  areas: ["math"],
  concepts: ["door-walker-limit"],
  triggers: {
    pt: ["limite de uma sucessão", "limite de uma função", "limite lateral"],
    en: ["sequence limit", "limit of a function", "one sided limit"],
  },
  antiTriggers: { pt: ["oscilação"], en: ["oscillation"] },
  holds: ["Sequence limits"],
  neverFor: ["oscillation"],
  parts: [
    { id: "walker", labelKey: "metaphor.door-walker-limit.walker.thing", standsFor: "Term" },
    { id: "door", labelKey: "metaphor.door-walker-limit.door.thing", standsFor: "Limit" },
  ],
  mapping: [
    {
      thingKey: "metaphor.door-walker-limit.walker.thing",
      conceptKey: "metaphor.door-walker-limit.walker.concept",
      param: "term",
    },
    {
      thingKey: "metaphor.door-walker-limit.door.thing",
      conceptKey: "metaphor.door-walker-limit.door.concept",
      param: "limit",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "A limit concerns values not travel time.",
      cardKey: "metaphor.door-walker-limit.breaks.bound-1.card",
    },
    { id: "bound-2", text: "The point may be undefined.", cardKey: "metaphor.door-walker-limit.breaks.bound-2.card" },
    { id: "bound-3", text: "Some limits do not exist.", cardKey: "metaphor.door-walker-limit.breaks.bound-3.card" },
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
