import { phase, ramp, pulse } from "../../motion";
// OpenStax Biology 2e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "trophic-relay-energy",
  version: 1,
  tier: "Q",
  source: "OpenStax Biology 2e",
  titleKey: "metaphor.trophic-relay-energy.title",
  areas: ["biologyGeology", "biology"],
  concepts: ["trophic-relay-energy"],
  triggers: {
    pt: ["níveis tróficos", "energia trófica", "cadeia alimentar", "eficiência ecológica"],
    en: ["trophic levels", "food chain", "ecological efficiency"],
  },
  antiTriggers: { pt: ["ciclos biogeoquímicos"], en: ["biogeochemical cycles"] },
  holds: ["Trophic energy transfer"],
  neverFor: ["biogeochemical cycles"],
  parts: [
    { id: "producer", labelKey: "metaphor.trophic-relay-energy.producer.thing", standsFor: "Producer" },
    { id: "primary", labelKey: "metaphor.trophic-relay-energy.primary.thing", standsFor: "Primary consumer" },
    { id: "secondary", labelKey: "metaphor.trophic-relay-energy.secondary.thing", standsFor: "Secondary consumer" },
  ],
  mapping: [
    {
      thingKey: "metaphor.trophic-relay-energy.producer.thing",
      conceptKey: "metaphor.trophic-relay-energy.producer.concept",
      param: "energy",
    },
    {
      thingKey: "metaphor.trophic-relay-energy.primary.thing",
      conceptKey: "metaphor.trophic-relay-energy.primary.concept",
      param: "first",
    },
    {
      thingKey: "metaphor.trophic-relay-energy.secondary.thing",
      conceptKey: "metaphor.trophic-relay-energy.secondary.concept",
      param: "second",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Ten percent is an average.", cardKey: "metaphor.trophic-relay-energy.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Matter cycles while energy dissipates.",
      cardKey: "metaphor.trophic-relay-energy.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "transfer", shows: "transfer", sets: ["energy", "efficiency"], seconds: 3 }],
  params: {
    energy: param("dimensionless", "kJ", "E", 10000, 0, 1e30, false),
    efficiency: param("dimensionless", "%", "η", 10, 0, 100, false),
    first: param("dimensionless", "kJ", "E1", 0, 0, 1e30, true),
    second: param("dimensionless", "kJ", "E2", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ first: (v.energy * v.efficiency) / 100, second: v.energy * (v.efficiency / 100) ** 2 }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      ...["producer", "primary", "secondary"].flatMap((key, i) => [
        p(
          key + ".cueHeat",
          "wave",
          (i - 1) * 1.84,
          0.77 - i * 0.78 + phase(u, i * 0.37, i * 0.37 + 0.55),
          0.46,
          0.49,
          0,
          i < 2 ? (1 - v.efficiency / 100) * pulse(u, i * 0.37 + 0.04, i * 0.37 + 0.56) : 0,
          { look: "faint" },
        ),
        p(key, "bucket", (i - 1) * 1.84, 0.77 - i * 0.78, 0, 0.91),
        p(
          key + ".level",
          "disc",
          (i - 1) * 1.84,
          0.22 - i * 0.78,
          0,
          [0.79, 0.084 + 4.4 * (v.efficiency / 100) ** i, 0.79],
          0,
          i === 0 ? 1 : ramp(u, i * 0.37 - 0.13, i * 0.37 + 0.14),
          { look: "accentFaint" },
        ),
      ]),
    ];
  }),
});
