import { ramp, pulse } from "../../motion";
// OpenStax Introduction to Philosophy, cap. 5
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "courtroom",
  version: 1,
  tier: "I",
  source: "OpenStax Introduction to Philosophy, cap. 5",
  titleKey: "metaphor.courtroom.title",
  areas: ["other", "logic"],
  concepts: ["courtroom"],
  triggers: { pt: ["ónus da prova", "apelo à ignorância"], en: ["burden of proof", "appeal to ignorance"] },
  antiTriggers: { pt: ["ética normativa"], en: ["normative ethics"] },
  holds: ["Burden of proof"],
  neverFor: ["normative ethics"],
  parts: [
    { id: "balance", labelKey: "metaphor.courtroom.balance.thing", standsFor: "Evidence" },
    { id: "judge", labelKey: "metaphor.courtroom.judge.thing", standsFor: "Judgement" },
    { id: "case", labelKey: "metaphor.courtroom.case.thing", standsFor: "Claim" },
  ],
  mapping: [
    { thingKey: "metaphor.courtroom.balance.thing", conceptKey: "metaphor.courtroom.balance.concept", param: null },
    { thingKey: "metaphor.courtroom.judge.thing", conceptKey: "metaphor.courtroom.judge.concept", param: null },
    { thingKey: "metaphor.courtroom.case.thing", conceptKey: "metaphor.courtroom.case.concept", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "Acquittal does not imply innocence.", cardKey: "metaphor.courtroom.breaks.bound-1.card" },
    { id: "bound-2", text: "Law has its own procedures.", cardKey: "metaphor.courtroom.breaks.bound-2.card" },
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
