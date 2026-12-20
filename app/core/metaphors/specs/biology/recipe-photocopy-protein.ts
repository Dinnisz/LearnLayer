import { stagger, ramp } from "../../motion";
// OpenStax Biology 2e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "recipe-photocopy-protein",
  version: 1,
  tier: "E",
  source: "OpenStax Biology 2e",
  titleKey: "metaphor.recipe-photocopy-protein.title",
  areas: ["biologyGeology", "biology"],
  concepts: ["recipe-photocopy-protein"],
  triggers: {
    pt: ["síntese proteica", "ribossomas", "rna mensageiro", "codão", "transcrição", "tradução genética"],
    en: ["protein synthesis", "ribosomes", "messenger rna", "codon", "transcription"],
  },
  antiTriggers: { pt: ["regulação génica"], en: ["gene regulation"] },
  holds: ["Protein synthesis"],
  neverFor: ["gene regulation"],
  parts: [
    { id: "copy", labelKey: "metaphor.recipe-photocopy-protein.copy.thing", standsFor: "Messenger RNA" },
    { id: "library", labelKey: "metaphor.recipe-photocopy-protein.library.thing", standsFor: "Nucleus" },
    { id: "cook", labelKey: "metaphor.recipe-photocopy-protein.cook.thing", standsFor: "Ribosome" },
    { id: "chain", labelKey: "metaphor.recipe-photocopy-protein.chain.thing", standsFor: "Protein" },
  ],
  mapping: [
    {
      thingKey: "metaphor.recipe-photocopy-protein.copy.thing",
      conceptKey: "metaphor.recipe-photocopy-protein.copy.concept",
      param: null,
    },
    {
      thingKey: "metaphor.recipe-photocopy-protein.library.thing",
      conceptKey: "metaphor.recipe-photocopy-protein.library.concept",
      param: null,
    },
    {
      thingKey: "metaphor.recipe-photocopy-protein.cook.thing",
      conceptKey: "metaphor.recipe-photocopy-protein.cook.concept",
      param: null,
    },
    {
      thingKey: "metaphor.recipe-photocopy-protein.chain.thing",
      conceptKey: "metaphor.recipe-photocopy-protein.chain.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "The transcript can be edited.",
      cardKey: "metaphor.recipe-photocopy-protein.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "A ribosome does not understand a recipe.",
      cardKey: "metaphor.recipe-photocopy-protein.breaks.bound-2.card",
    },
    {
      id: "bound-3",
      text: "Proteins still need to fold.",
      cardKey: "metaphor.recipe-photocopy-protein.breaks.bound-3.card",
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
          stagger(i, 6, ramp(u, 0.32, 1), 0.8),
          {
            label: state.items?.[i],
          },
        ),
      ),
    ];
  }),
});
