// OpenStax UP1 §16
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "rope-wave",
  version: 1,
  tier: "Q",
  source: "OpenStax UP1 §16",
  titleKey: "metaphor.rope-wave.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["rope-wave"],
  triggers: {
    pt: ["onda transversal", "onda longitudinal", "ondas estacionárias", "comprimento de onda"],
    en: ["transverse wave", "longitudinal wave", "standing wave", "wavelength"],
  },
  antiTriggers: { pt: ["dupla fenda", "fotão", "balmer"], en: ["double slit", "photon", "balmer"] },
  holds: ["Wave propagation"],
  neverFor: ["double slit,photon,balmer"],
  parts: [
    { id: "crest", labelKey: "metaphor.rope-wave.crest.thing", standsFor: "Wavelength" },
    { id: "rope", labelKey: "metaphor.rope-wave.rope.thing", standsFor: "Frequency" },
    { id: "travel", labelKey: "metaphor.rope-wave.travel.thing", standsFor: "Speed" },
  ],
  mapping: [
    { thingKey: "metaphor.rope-wave.crest.thing", conceptKey: "metaphor.rope-wave.crest.concept", param: "wavelength" },
    { thingKey: "metaphor.rope-wave.rope.thing", conceptKey: "metaphor.rope-wave.rope.concept", param: "f" },
    { thingKey: "metaphor.rope-wave.travel.thing", conceptKey: "metaphor.rope-wave.travel.concept", param: "speed" },
  ],
  breaks: [
    { id: "bound-1", text: "People choose when to stand.", cardKey: "metaphor.rope-wave.breaks.bound-1.card" },
    { id: "bound-2", text: "Light needs no medium.", cardKey: "metaphor.rope-wave.breaks.bound-2.card" },
    { id: "bound-3", text: "Sound in air is longitudinal.", cardKey: "metaphor.rope-wave.breaks.bound-3.card" },
  ],
  variants: ["rope", "stadium", "slinky"],
  actions: [{ id: "travel", shows: "travel", sets: ["wavelength", "f"], seconds: 3 }],
  params: {
    wavelength: param("length", "m", "λ", 2, 1e-10, 1e30, false),
    f: param("rate", "Hz", "f", 5, 1e-10, 1e30, false),
    speed: param("speed", "m/s", "v", 0, 0, 1e30, true),
    period: param("time", "s", "T", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ speed: v.wavelength * v.f, period: 1 / v.f }),
  ...compose((state, _a, u) => {
    const mode = state.variant;
    const n = mode === "stadium" ? 10 : 39;
    return [
      ...seq(n, (i) => {
        const x = i / (n - 1),
          y = Math.sin(4 * pi * (x - u * 0.81)) * 0.68;
        return p(
          i === Math.floor(n / 2) ? "crest" : "rope." + i,
          mode === "stadium" ? "person" : "sphere",
          (x - 0.5) * 5 + (mode === "slinky" ? y * 0.42 : 0),
          mode === "slinky" ? 0 : y,
          0,
          mode === "stadium" ? 0.59 : mode === "slinky" ? [0.06, 0.64, 0.64] : 0.14,
        );
      }),
      p("travel", "arrow", u * 2 - 1, 1.25, 0, 0.84),
    ];
  }),
});
