import { ramp, pulse } from "../../motion";
// OpenStax Writing Guide / IAVE Português e História
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "drumbeat-meter",
  version: 1,
  tier: "E",

  areas: ["reading", "text"],
  concepts: ["drumbeat-meter"],
  triggers: {
    pt: [
      "sílabas métricas",
      "decassílabo",
      "redondilha",
      "escansão",
      "sílaba métrica",
      "número de sílabas métricas",
      "faz a escansão",
      "métrica do verso",
      "decassílabos",
      "esquema métrico",
    ],
    en: ["metrical syllables", "poetic meter", "scansion", "syllable count"],
  },
  antiTriggers: { pt: ["interpretação do poema"], en: ["poem interpretation"] },
  holds: ["Poetic metre"],
  neverFor: ["poem interpretation"],
  parts: [
    { id: "drum", standsFor: "Line" },
    { id: "stick", standsFor: "Metrical syllable" },
  ],
  mapping: [
    { part: "drum", param: null },
    {
      part: "stick",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Elision changes the count." },
    { id: "bound-2", text: "Poets break rules deliberately." },
  ],
  variants: ["standard"],
  actions: [{ id: "beat", shows: "beat", sets: ["n"], seconds: 3 }],
  params: { n: param("count", "", "n", 10, 1, 16, false), beats: param("count", "", "beats", 0, 0, 1e30, true) },
  calculate: (v, _mode) => ({ beats: v.n }),
  ...compose((state, _a, _u, u) => {
    const v = state.values;
    return [
      p("drum", "disc", 0, -0.62, 0, [1.55, 6.12, 1.55]),
      p("stick", "block", 0.63, 0.32 + 0.43 * Math.abs(Math.sin(v.n * pi * u)), 0, [1.31, 0.085, 0.085], 0.39),
      ...seq(v.n, (i) =>
        p(
          "stick." + i,
          "sphere",
          (i - (v.n - 1) / 2) * 0.34,
          1.51,
          0,
          0.16 + (i === v.n - 1 ? 0.14 : 0.06) * pulse(u * v.n - i),
          0,
          ramp(u * v.n - i, 0, 0.52),
        ),
      ),
    ];
  }),
});
