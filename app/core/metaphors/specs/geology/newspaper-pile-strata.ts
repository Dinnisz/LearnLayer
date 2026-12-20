import { stagger } from "../../motion";
// Earle, Physical Geology 2e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "newspaper-pile-strata",
  version: 1,
  tier: "E",
  source: "Earle, Physical Geology 2e",
  titleKey: "metaphor.newspaper-pile-strata.title",
  areas: ["biologyGeology", "geology"],
  concepts: ["newspaper-pile-strata"],
  triggers: {
    pt: ["sobreposição dos estratos", "datação relativa", "camadas sedimentares", "estratos"],
    en: ["superposition of strata", "relative dating", "sedimentary layers"],
  },
  antiTriggers: { pt: ["datação absoluta"], en: ["absolute dating"] },
  holds: ["Relative dating"],
  neverFor: ["absolute dating"],
  parts: [
    { id: "papers", labelKey: "metaphor.newspaper-pile-strata.papers.thing", standsFor: "Strata" },
    { id: "bottom", labelKey: "metaphor.newspaper-pile-strata.bottom.thing", standsFor: "Oldest" },
  ],
  mapping: [
    {
      thingKey: "metaphor.newspaper-pile-strata.papers.thing",
      conceptKey: "metaphor.newspaper-pile-strata.papers.concept",
      param: null,
    },
    {
      thingKey: "metaphor.newspaper-pile-strata.bottom.thing",
      conceptKey: "metaphor.newspaper-pile-strata.bottom.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Faults and folds can invert layers.",
      cardKey: "metaphor.newspaper-pile-strata.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "There may be missing intervals.",
      cardKey: "metaphor.newspaper-pile-strata.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "stack", shows: "stack", sets: ["items"], seconds: 3 }],
  params: { items: param("count", "", "items", 5, 2, 7, false) },
  calculate: (_v, _mode) => ({}),
  ...compose((state, _a, u) => {
    const n = state.items?.length ?? 5;
    return seq(state.items?.length ?? 5, (i) =>
      p(
        i ? "papers." + i : "bottom",
        "block",
        0.049 * i,
        -0.98 + 0.38 * i + (1 - stagger(i, n, u, 0.77)) * 0.97,
        0,
        [2.56, 0.29, 1.71],
        i * 0.018,
        stagger(i, n, u, 0.77),
        { label: state.items?.[i] },
      ),
    );
  }),
});
