import { ramp, pulse } from "../../motion";
// OpenStax Introduction to Philosophy, cap. 5
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "courtroom",
  version: 1,
  tier: "I",

  areas: ["other", "logic"],
  concepts: ["courtroom"],
  triggers: { pt: ["ónus da prova", "apelo à ignorância"], en: ["burden of proof", "appeal to ignorance"] },
  antiTriggers: { pt: ["ética normativa"], en: ["normative ethics"] },
  holds: ["Burden of proof"],
  neverFor: ["normative ethics"],
  parts: [
    { id: "balance", standsFor: "Evidence" },
    { id: "judge", standsFor: "Judgement" },
    { id: "case", standsFor: "Claim" },
  ],
  mapping: [
    { part: "balance", param: null },
    { part: "judge", param: null },
    { part: "case", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "Acquittal does not imply innocence." },
    { id: "bound-2", text: "Law has its own procedures." },
  ],
  variants: ["standard"],
  actions: [{ id: "weigh", shows: "weigh", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("judge", "person", 1.02, 0.52, -0.65, 1.33),
      p("case", "counter", 0.97, -0.55, 0.18, 1.49),
      p("balance", "scale", -1.59, 0.18, 0, 1.25, -0.27 * pulse(u, 0.34, 1)),
      p("case.file", "card", -1.09, 1.4 - ramp(u, 0.02, 0.57) * 1.48, 0.21, 0.45),
    ];
  }),
});
