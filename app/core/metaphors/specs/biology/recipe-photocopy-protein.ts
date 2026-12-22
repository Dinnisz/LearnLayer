import { stagger, ramp } from "../../motion";
// OpenStax Biology 2e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "recipe-photocopy-protein",
  version: 1,
  tier: "E",

  areas: ["biologyGeology", "biology"],
  concepts: ["recipe-photocopy-protein"],
  triggers: {
    pt: [
      "síntese proteica",
      "ribossomas",
      "rna mensageiro",
      "codão",
      "transcrição",
      "tradução genética",
      "mrna",
      "aminoácidos",
      "tradução",
      "codões",
      "código genético",
      "ribossoma",
      "anticodão",
    ],
    en: [
      "protein synthesis",
      "ribosomes",
      "messenger rna",
      "codon",
      "transcription",
      "mrna",
      "amino acids",
      "translation",
    ],
  },
  antiTriggers: { pt: ["regulação génica"], en: ["gene regulation"] },
  holds: ["Protein synthesis"],
  neverFor: ["gene regulation"],
  parts: [
    { id: "copy", standsFor: "Messenger RNA" },
    { id: "library", standsFor: "Nucleus" },
    { id: "cook", standsFor: "Ribosome" },
    { id: "chain", standsFor: "Protein" },
  ],
  mapping: [
    {
      part: "copy",
      param: null,
    },
    {
      part: "library",
      param: null,
    },
    {
      part: "cook",
      param: null,
    },
    {
      part: "chain",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "The transcript can be edited.",
    },
    {
      id: "bound-2",
      text: "A ribosome does not understand a recipe.",
    },
    {
      id: "bound-3",
      text: "Proteins still need to fold.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "read", shows: "read", sets: ["items"], seconds: 3 }],
  params: { items: param("count", "", "items", 3, 1, 6, false) },
  calculate: (_v, _mode) => ({}),
  ...compose((state, _a, u) => {
    return [
      p("library", "shelf", -1.82, 0.05, 0, 1.28),
      p("copy", "card", -1.75 + 2.56 * ramp(u, 0, 0.45), 0.51, 0.5, 0.75),
      p("cook", "person", 1.77, 0.25, 0, 1.42, 0, true, { pose: "point" }),
      ...seq(6, (i) =>
        p(
          "chain." + i,
          "sphere",
          0.16 + i * 0.38,
          -0.67 + 0.12 * Math.sin(i),
          0.72,
          0.26,
          0,
          i < (state.items?.length ?? 6) ? stagger(i, state.items?.length ?? 6, ramp(u, 0.32, 1), 0.8) : 0,
          {
            label: state.items?.[i],
          },
        ),
      ),
    ];
  }),
});
