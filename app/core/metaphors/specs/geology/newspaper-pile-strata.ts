import { stagger } from "../../motion";
// Earle, Physical Geology 2e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "newspaper-pile-strata",
  version: 1,
  tier: "E",

  areas: ["biologyGeology", "geology"],
  concepts: ["newspaper-pile-strata"],
  triggers: {
    pt: [
      "sobreposição dos estratos",
      "datação relativa",
      "camadas sedimentares",
      "estratos",
      "princípio da sobreposição",
      "sequência sedimentar",
      "camada mais recente",
      "camada mais antiga",
      "sequência estratigráfica",
      "rochas estratificadas",
    ],
    en: [
      "superposition of strata",
      "relative dating",
      "sedimentary layers",
      "superposition",
      "oldest layer",
      "youngest layer",
      "strata",
    ],
  },
  antiTriggers: { pt: ["datação absoluta"], en: ["absolute dating"] },
  holds: ["Relative dating"],
  neverFor: ["absolute dating"],
  parts: [
    { id: "papers", standsFor: "Strata" },
    { id: "bottom", standsFor: "Oldest" },
  ],
  mapping: [
    {
      part: "papers",
      param: null,
    },
    {
      part: "bottom",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Faults and folds can invert layers.",
    },
    {
      id: "bound-2",
      text: "There may be missing intervals.",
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
