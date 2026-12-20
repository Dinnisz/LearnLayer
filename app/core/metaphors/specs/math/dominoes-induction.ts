import { stagger } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "dominoes-induction",
  version: 1,
  tier: "E",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.dominoes-induction.title",
  areas: ["math"],
  concepts: ["dominoes-induction"],
  triggers: {
    pt: ["indução matemática", "passo indutivo", "princípio de indução", "recorrência"],
    en: ["mathematical induction", "inductive step", "recurrence"],
  },
  antiTriggers: { pt: ["prova direta"], en: ["direct proof"] },
  holds: ["Mathematical induction"],
  neverFor: ["direct proof"],
  parts: [
    { id: "first", labelKey: "metaphor.dominoes-induction.first.thing", standsFor: "Base case" },
    { id: "row", labelKey: "metaphor.dominoes-induction.row.thing", standsFor: "Inductive step" },
  ],
  mapping: [
    {
      thingKey: "metaphor.dominoes-induction.first.thing",
      conceptKey: "metaphor.dominoes-induction.first.concept",
      param: null,
    },
    {
      thingKey: "metaphor.dominoes-induction.row.thing",
      conceptKey: "metaphor.dominoes-induction.row.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Natural numbers do not end.", cardKey: "metaphor.dominoes-induction.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Strong induction may require several earlier cases.",
      cardKey: "metaphor.dominoes-induction.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "topple", phases: [0, 0.26, 0.42, 0.56, 0.73, 1], shows: "topple", sets: ["n", "first", "step"], seconds: 3 },
  ],
  params: {
    n: param("count", "", "n", 7, 2, 10, false),
    first: param("dimensionless", "", "first", 1, 0, 1e30, false),
    step: param("dimensionless", "", "step", 2, 0, 1e30, false),
    term: param("dimensionless", "", "term", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ term: v.first + (v.n - 1) * v.step }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return seq(v.n, (i) => {
      const a = -1.05 * stagger(i, v.n, u, (v.n - 1) / (v.n + 0.55));
      return p(
        i ? "row." + i : "first",
        "block",
        (i - (v.n - 1) * 0.5) * 0.51 - 0.67 * Math.sin(a),
        0.67 * Math.cos(a) - 0.67,
        0,
        [0.15, 1.21, 0.69],
        a,
      );
    });
  }),
});
