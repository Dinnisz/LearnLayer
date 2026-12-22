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
  triggers: {
    pt: [
      "ónus da prova",
      "apelo à ignorância",
      "ónus",
      "obrigação de provar",
      "falácia do apelo à ignorância",
      "quem afirma",
    ],
    en: ["burden of proof", "appeal to ignorance"],
  },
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
    // The evidence is laid on the bench, then carried in an arc to the scale's pan, which only tips once it lands.
    const carry = ramp(u, 0.36, 0.56);
    return [
      p("judge", "person", 1.02, 0.52, -0.65, 1.33),
      p("case", "counter", 0.97, -0.55, 0.18, 1.49),
      p("balance", "scale", -1.59, 0.18, 0, 1.25, -0.27 * pulse(u, 0.5, 1)),
      p(
        "case.file",
        "card",
        -1.09 + 2.06 * (1 - carry),
        // Written as before (1.4 − 1.48) so the settled pose stays exactly where it was.
        1.4 -
          1.48 +
          0.5 * (1 - carry) +
          (carry < 1 ? 0.9 * Math.sin(Math.PI * carry) : 0) +
          0.35 * (1 - ramp(u, 0.16, 0.26)),
        0.21,
        0.45,
        0,
        ramp(u, 0.16, 0.24),
      ),
    ];
  }),
});
