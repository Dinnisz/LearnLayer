import { ramp, pulse } from "../../motion";
// OpenStax Writing Guide / IAVE Português e História
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "drumbeat-meter",
  version: 1,
  tier: "E",
  source: "OpenStax Writing Guide / IAVE Português e História",
  titleKey: "metaphor.drumbeat-meter.title",
  areas: ["reading", "text"],
  concepts: ["drumbeat-meter"],
  triggers: {
    pt: ["sílabas métricas", "decassílabo", "redondilha", "escansão"],
    en: ["metrical syllables", "poetic meter", "scansion"],
  },
  antiTriggers: { pt: ["interpretação do poema"], en: ["poem interpretation"] },
  holds: ["Poetic metre"],
  neverFor: ["poem interpretation"],
  parts: [
    { id: "drum", labelKey: "metaphor.drumbeat-meter.drum.thing", standsFor: "Line" },
    { id: "stick", labelKey: "metaphor.drumbeat-meter.stick.thing", standsFor: "Metrical syllable" },
  ],
  mapping: [
    { thingKey: "metaphor.drumbeat-meter.drum.thing", conceptKey: "metaphor.drumbeat-meter.drum.concept", param: null },
    {
      thingKey: "metaphor.drumbeat-meter.stick.thing",
      conceptKey: "metaphor.drumbeat-meter.stick.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Elision changes the count.", cardKey: "metaphor.drumbeat-meter.breaks.bound-1.card" },
    { id: "bound-2", text: "Poets break rules deliberately.", cardKey: "metaphor.drumbeat-meter.breaks.bound-2.card" },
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
