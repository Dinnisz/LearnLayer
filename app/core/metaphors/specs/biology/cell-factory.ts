import { pulse, stepTime } from "../../motion";
// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "cell-factory",
  version: 1,
  tier: "I",

  areas: ["biologyGeology", "biology"],
  concepts: ["cell-factory"],
  triggers: {
    pt: [
      "organelos",
      "organitos",
      "estrutura celular",
      "mitocôndria",
      "complexo de golgi",
      "organelo",
      "ribossomas",
      "retículo endoplasmático",
      "célula eucariótica",
      "exportada pela célula",
      "exocitose",
    ],
    en: [
      "organelles",
      "cell structure",
      "mitochondria",
      "golgi apparatus",
      "organelle",
      "golgi",
      "endoplasmic reticulum",
      "eukaryotic cell",
    ],
  },
  antiTriggers: { pt: ["ciclo celular"], en: ["cell cycle"] },
  holds: ["Cell organelles"],
  neverFor: ["cell cycle"],
  parts: [
    { id: "belt", standsFor: "Ribosomes" },
    { id: "office", standsFor: "Nucleus" },
    { id: "power", standsFor: "Mitochondrion" },
    { id: "gate", standsFor: "Membrane" },
    { id: "pack", standsFor: "Golgi" },
  ],
  mapping: [
    { part: "belt", param: null },
    { part: "office", param: null },
    { part: "power", param: null },
    { part: "gate", param: null },
    { part: "pack", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "Cells self-organize." },
    { id: "bound-2", text: "Many compartments lack walls." },
  ],
  variants: ["standard"],
  actions: [
    { id: "transport", camera: { focus: "pack", dolly: 0.085, orbit: 5 }, shows: "transport", sets: [], seconds: 3 },
  ],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("office", "room", -1.82, 0.38, -0.88, 1.08),
      p("power", "factory", 0.34, 0.42, -0.97, 0.91),
      p("gate", "door", 2.18, 0.06, -0.31, 0.91),
      p("belt", "belt", 0, -0.52, 0.62, 1.51),
      p("pack", "block", stepTime(u, 3) * 2.35 - 1.21, 0.06 + 0.19 * pulse((3 * u) % 1), 0.65, 0.42),
    ];
  }),
});
