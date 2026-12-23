import { stagger } from "../../motion";
// OpenStax UP1 §17.7
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "duck-doppler",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["duck-doppler"],
  triggers: {
    pt: [
      "doppler",
      "frequência ouvida",
      "efeito doppler",
      "sirene",
      "ambulância",
      "fonte sonora em movimento",
      "mais agudo",
      "mais grave",
      "apita",
    ],
    en: [
      "doppler",
      "observed frequency",
      "siren",
      "ambulance",
      "doppler effect",
      "higher pitch",
      "lower pitch",
      "higher pitched",
    ],
  },
  antiTriggers: { pt: ["relativista", "cone de mach"], en: ["relativistic", "mach cone"] },
  holds: ["Doppler shift"],
  neverFor: ["relativistic,mach cone"],
  parts: [
    { id: "duck", standsFor: "Source" },
    { id: "front", standsFor: "Observed frequency" },
  ],
  mapping: [
    { part: "duck", param: "source" },
    {
      part: "front",
      param: "heard",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Light requires relativity." },
    { id: "bound-2", text: "Moving the listener is different." },
  ],
  variants: ["towards", "away"],
  actions: [{ id: "swim", shows: "swim", sets: ["source", "speed", "f"], seconds: 3 }],
  params: {
    source: param("speed", "m/s", "vs", 2, 0, 1e30, false),
    speed: param("speed", "m/s", "v", 5, 1e-8, 1e30, false),
    f: param("rate", "Hz", "f", 80, 1e-8, 1e30, false),
    heard: param("rate", "Hz", "f′", 0, 0, 1e30, true),
  },
  calculate: (v, mode) => ({
    heard: v.source < v.speed ? (v.f * v.speed) / (v.speed + (mode === "away" ? 1 : -1) * v.source) : NaN,
  }),
  ...compose((_state, _a, u) => {
    const x = (2 * u - 1) * 1.55;
    return [
      p("duck", "sphere", x, 0.24, 0, [0.81, 0.51, 0.5]),
      p("duck.head", "sphere", x + 0.37, 0.64, 0, 0.4),
      p("duck.beak", "block", x + 0.68, 0.59, 0, [0.19, 0.08, 0.14]),
      ...seq(5, (i) =>
        p(
          "front." + i,
          "rim",
          1.55 - 0.33 * i - (1 - u) * 3.1 * (1 - stagger(4 - i, 5, u)),
          0,
          0,
          (0.3 + 0.44 * i) * stagger(4 - i, 5, u),
          [pi / 2, 0, 0],
          stagger(4 - i, 5, u),
        ),
      ),
    ];
  }),
});
