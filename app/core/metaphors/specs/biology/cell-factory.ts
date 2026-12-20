import { pulse, stepTime } from "../../motion";
// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "cell-factory",
  version: 1,
  tier: "I",
  source: "OpenStax Biology 2e",
  titleKey: "metaphor.cell-factory.title",
  areas: ["biologyGeology", "biology"],
  concepts: ["cell-factory"],
  triggers: {
    pt: ["organelos", "organitos", "estrutura celular", "mitocôndria", "complexo de golgi"],
    en: ["organelles", "cell structure", "mitochondria", "golgi apparatus"],
  },
  antiTriggers: { pt: ["ciclo celular"], en: ["cell cycle"] },
  holds: ["Cell organelles"],
  neverFor: ["cell cycle"],
  parts: [
    { id: "belt", labelKey: "metaphor.cell-factory.belt.thing", standsFor: "Ribosomes" },
    { id: "office", labelKey: "metaphor.cell-factory.office.thing", standsFor: "Nucleus" },
    { id: "power", labelKey: "metaphor.cell-factory.power.thing", standsFor: "Mitochondrion" },
    { id: "gate", labelKey: "metaphor.cell-factory.gate.thing", standsFor: "Membrane" },
    { id: "pack", labelKey: "metaphor.cell-factory.pack.thing", standsFor: "Golgi" },
  ],
  mapping: [
    { thingKey: "metaphor.cell-factory.belt.thing", conceptKey: "metaphor.cell-factory.belt.concept", param: null },
    { thingKey: "metaphor.cell-factory.office.thing", conceptKey: "metaphor.cell-factory.office.concept", param: null },
    { thingKey: "metaphor.cell-factory.power.thing", conceptKey: "metaphor.cell-factory.power.concept", param: null },
    { thingKey: "metaphor.cell-factory.gate.thing", conceptKey: "metaphor.cell-factory.gate.concept", param: null },
    { thingKey: "metaphor.cell-factory.pack.thing", conceptKey: "metaphor.cell-factory.pack.concept", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "Cells self-organize.", cardKey: "metaphor.cell-factory.breaks.bound-1.card" },
    { id: "bound-2", text: "Many compartments lack walls.", cardKey: "metaphor.cell-factory.breaks.bound-2.card" },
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
