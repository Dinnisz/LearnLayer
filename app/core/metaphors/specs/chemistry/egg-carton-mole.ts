import { stagger, stepTime } from "../../motion";
// OpenStax Chemistry 2e §3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "egg-carton-mole",
  version: 1,
  tier: "Q",
  source: "OpenStax Chemistry 2e §3",
  titleKey: "metaphor.egg-carton-mole.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["egg-carton-mole"],
  triggers: {
    pt: ["avogadro", "massa molar", "quantidade de matéria", "número de partículas"],
    en: ["avogadro", "molar mass", "amount of substance"],
  },
  antiTriggers: { pt: ["concentração"], en: ["concentration"] },
  holds: ["Moles and molar mass"],
  neverFor: ["concentration"],
  parts: [
    { id: "eggs", labelKey: "metaphor.egg-carton-mole.eggs.thing", standsFor: "Particles" },
    { id: "pack", labelKey: "metaphor.egg-carton-mole.pack.thing", standsFor: "Amount" },
    { id: "scale", labelKey: "metaphor.egg-carton-mole.scale.thing", standsFor: "Mass" },
  ],
  mapping: [
    {
      thingKey: "metaphor.egg-carton-mole.eggs.thing",
      conceptKey: "metaphor.egg-carton-mole.eggs.concept",
      param: "N",
    },
    {
      thingKey: "metaphor.egg-carton-mole.pack.thing",
      conceptKey: "metaphor.egg-carton-mole.pack.concept",
      param: "n",
    },
    {
      thingKey: "metaphor.egg-carton-mole.scale.thing",
      conceptKey: "metaphor.egg-carton-mole.scale.concept",
      param: "m",
    },
  ],
  breaks: [
    { id: "bound-1", text: "A mole is unimaginably large.", cardKey: "metaphor.egg-carton-mole.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Equal amounts may have different masses.",
      cardKey: "metaphor.egg-carton-mole.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "pack", shows: "pack", sets: ["m", "M"], seconds: 3 }],
  params: {
    m: param("dimensionless", "g", "m", 36, 0, 1e30, false),
    M: param("dimensionless", "g/mol", "M", 18, 1e-9, 1e30, false),
    n: param("dimensionless", "mol", "n", 0, 0, 1e30, true),
    N: param("dimensionless", "", "N", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ n: v.m / v.M, N: (v.m / v.M) * 6.02214076e23 }),
  ...compose((state, _a, u) => {
    return [
      p("pack", "block", -1, -0.54, 0, [1.99, 0.31, 1.63]),
      ...seq(12, (i) =>
        p(
          "eggs." + i,
          "sphere",
          -1.92 + (i % 4) * 0.61,
          -0.12 + (0.4 - 0.4 * stagger(Math.floor(i / 4), 3, u)),
          Math.floor(i / 4) * 0.6 - 0.61,
          [0.4, 0.62, 0.4],
          0,
          stagger(Math.floor(i / 4), 3, u),
        ),
      ),
      p("scale", "scale", 1.64, 0.18, 0, 0.97, 0, true, {
        label:
          u < 1
            ? (state.values.n ? (state.values.N / state.values.n) * stepTime(Math.min(1, u * 1.12), 3) : 0)
                .toExponential(2)
                .replace("e+23", "×10²³")
            : undefined,
      }),
    ];
  }),
});
