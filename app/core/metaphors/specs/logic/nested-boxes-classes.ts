import { ramp } from "../../motion";
// OpenStax Introduction to Philosophy, cap. 5
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { Syllogism } from "../../../illustrations/animated/syllogism";
export default spec({
  id: "nested-boxes-classes",
  version: 1,
  tier: "E",
  source: "OpenStax Introduction to Philosophy, cap. 5",
  titleKey: "metaphor.nested-boxes-classes.title",
  areas: ["other", "logic"],
  concepts: ["nested-boxes-classes"],
  triggers: { pt: ["silogismo", "inclusão de classes"], en: ["syllogism", "class inclusion"] },
  antiTriggers: { pt: ["modal", "alguns"], en: ["modal", "some"] },
  holds: ["Categorical syllogisms"],
  neverFor: ["modal,some"],
  parts: [
    { id: "inner", labelKey: "metaphor.nested-boxes-classes.inner.thing", standsFor: "Subject" },
    { id: "outer", labelKey: "metaphor.nested-boxes-classes.outer.thing", standsFor: "Predicate" },
    { id: "middle", labelKey: "metaphor.nested-boxes-classes.middle.thing", standsFor: "Middle term" },
  ],
  mapping: [
    {
      thingKey: "metaphor.nested-boxes-classes.inner.thing",
      conceptKey: "metaphor.nested-boxes-classes.inner.concept",
      param: null,
    },
    {
      thingKey: "metaphor.nested-boxes-classes.outer.thing",
      conceptKey: "metaphor.nested-boxes-classes.outer.concept",
      param: null,
    },
    {
      thingKey: "metaphor.nested-boxes-classes.middle.thing",
      conceptKey: "metaphor.nested-boxes-classes.middle.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Partial overlap needs a Venn diagram.",
      cardKey: "metaphor.nested-boxes-classes.breaks.bound-1.card",
    },
    { id: "bound-2", text: "A class may be empty.", cardKey: "metaphor.nested-boxes-classes.breaks.bound-2.card" },
  ],
  variants: ["AAA"],
  actions: [{ id: "nest", shows: "nest", sets: ["figure"], seconds: 3 }],
  params: {
    figure: param("count", "", "figure", 1, 1, 4, false),
    valid: param("count", "", "valid", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ valid: Number(new Syllogism(0, 0, 0, v.figure).verdict === "valid") }),
  ...compose((_state, _a, u) => {
    return [
      p("outer", "block", 0, 0, 0, 2.51, 0, true, { look: "faint" }),
      p("middle", "block", 0, 1.2 * (1 - ramp(u, 0, 0.51)), 0, 1.7, 0, true, { look: "structure" }),
      p("inner", "block", 0, 1.94 * (1 - ramp(u, 0.39, 1)), 0, 0.87),
    ];
  }),
});
