// OpenStax UP1 §16
import { ramp } from "../../motion";
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "rope-wave",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["rope-wave"],
  triggers: {
    pt: [
      "onda transversal",
      "onda longitudinal",
      "ondas estacionárias",
      "comprimento de onda",
      "propaga-se numa corda",
      "velocidade de propagação",
      "onda mecânica",
      "propagação de ondas",
      "frente de onda",
      "numa corda",
      "frequência da onda",
    ],
    en: [
      "transverse wave",
      "longitudinal wave",
      "standing wave",
      "wavelength",
      "wave on a string",
      "wave speed",
      "wave propagation",
      "wave front",
    ],
  },
  antiTriggers: { pt: ["dupla fenda", "fotão", "balmer"], en: ["double slit", "photon", "balmer"] },
  holds: ["Wave propagation"],
  neverFor: ["double slit,photon,balmer"],
  parts: [
    { id: "crest", standsFor: "Wavelength" },
    { id: "rope", standsFor: "Frequency" },
    { id: "travel", standsFor: "Speed" },
  ],
  mapping: [
    { part: "crest", param: "wavelength" },
    { part: "rope", param: "f" },
    { part: "travel", param: "speed" },
  ],
  breaks: [
    { id: "bound-1", text: "People choose when to stand." },
    { id: "bound-2", text: "Light needs no medium." },
    { id: "bound-3", text: "Sound in air is longitudinal." },
  ],
  variants: ["rope", "stadium", "slinky"],
  actions: [
    { id: "travel", shows: "travel", sets: ["wavelength", "f"], seconds: 3 },
    {
      id: "higher",
      phases: [0, 0.35, 1],
      shows: "double the frequency: same speed, half the wavelength",
      sets: [],
      seconds: 3.5,
    },
    {
      id: "toGraph",
      phases: [0, 0.2, 0.7, 1],
      shows: "the real thing: the rope becomes the graph y(x) at one instant, with λ between two crests",
      sets: [],
      seconds: 3,
      bridge: true,
    },
  ],
  params: {
    wavelength: param("length", "m", "λ", 2, 1e-10, 1e30, false),
    f: param("rate", "Hz", "f", 5, 1e-10, 1e30, false),
    speed: param("speed", "m/s", "v", 0, 0, 1e30, true),
    period: param("time", "s", "T", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ speed: v.wavelength * v.f, period: 1 / v.f }),
  ...compose((state, action, raw) => {
    const mode = state.variant;
    // toGraph: the rope freezes where travel ends and thins into a curve; axes and a λ bracket between two crests
    // turn it into the graph of y(x) at that instant.
    const graph = action === "toGraph",
      u = graph ? 1 : raw,
      morph = graph ? ramp(raw, 0.2, 0.7) : 0,
      thin = 1 - 0.55 * morph,
      crest = (0.81 + 0.125 - 0.5 - 0.5) * 5,
      span = 0.5 * 5;
    const n = mode === "stadium" ? 10 : 39;
    // higher: v = λ f stays, so twice the frequency packs twice the crests into the same rope.
    const v = state.values,
      k = 4 * pi * (action === "higher" ? (v.wavelength / (v.speed / (2 * v.f))) ** ramp(u, 0, 0.35) : 1);
    return [
      ...seq(n, (i) => {
        const x = i / (n - 1),
          y = Math.sin(k * (x - u * 0.81)) * 0.68;
        return p(
          i === Math.floor(n / 2) ? "crest" : "rope." + i,
          mode === "stadium" ? "person" : "sphere",
          (x - 0.5) * 5 + (mode === "slinky" ? y * 0.42 : 0),
          mode === "slinky" ? 0 : y,
          0,
          mode === "stadium" ? 0.59 * thin : mode === "slinky" ? [0.06, 0.64 * thin, 0.64 * thin] : 0.14 * thin,
        );
      }),
      p("travel", "arrow", u * 2 - 1, 1.25, 0, 0.84, 0, 1 - morph),
      p("travel.cueAxisX", "arrow", 0, 0, -0.05, [3.2, 0.3, 0.3], 0, morph),
      p("travel.cueAxisY", "arrow", -2.7, 0, -0.05, [1.05, 0.3, 0.3], pi / 2, morph),
      p("travel.cueX", "sphere", 2.75, -0.12, 0, 0.02, 0, morph, { label: "x" }),
      p("travel.cueY", "sphere", -2.7, 0.95, 0, 0.02, 0, morph, { label: "y" }),
      p("crest.cueLambda", "arrow", crest + span / 2, 0.95, 0, [span / 1.7, 0.35, 0.35], 0, morph, { label: "λ" }),
    ];
  }),
});
