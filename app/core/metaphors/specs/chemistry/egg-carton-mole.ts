import { stagger, stepTime, ramp } from "../../motion";
// OpenStax Chemistry 2e §3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "egg-carton-mole",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["egg-carton-mole"],
  triggers: {
    pt: [
      "avogadro",
      "massa molar",
      "quantidade de matéria",
      "número de partículas",
      "massas molares",
      "número de moles",
      "número de mol",
      "número de moléculas",
      "constante de avogadro",
    ],
    en: ["avogadro", "molar mass", "amount of substance", "number of moles"],
  },
  antiTriggers: { pt: ["concentração"], en: ["concentration"] },
  holds: ["Moles and molar mass"],
  neverFor: ["concentration"],
  parts: [
    { id: "eggs", standsFor: "Particles" },
    { id: "pack", standsFor: "Amount" },
    { id: "scale", standsFor: "Mass" },
  ],
  mapping: [
    {
      part: "eggs",
      param: "N",
    },
    {
      part: "pack",
      param: "n",
    },
    {
      part: "scale",
      param: "m",
    },
  ],
  breaks: [
    { id: "bound-1", text: "A mole is unimaginably large." },
    {
      id: "bound-2",
      text: "Equal amounts may have different masses.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "pack", shows: "pack", sets: ["m", "M"], seconds: 3 },
    {
      id: "heavier",
      shows: "same dozen of heavier eggs: the same amount, twice the mass",
      sets: [],
      seconds: 3,
    },
  ],
  params: {
    m: param("dimensionless", "g", "m", 36, 0, 1e30, false),
    M: param("dimensionless", "g/mol", "M", 18, 1e-9, 1e30, false),
    n: param("dimensionless", "mol", "n", 0, 0, 1e30, true),
    N: param("dimensionless", "", "N", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ n: v.m / v.M, N: (v.m / v.M) * 6.02214076e23 }),
  ...compose((state, action, raw) => {
    // heavier: the carton stays full (same n) while each egg doubles its mass, so m = n M doubles on the scale.
    const heavier = action === "heavier",
      u = heavier ? 1 : raw,
      grow = heavier ? ramp(raw, 0.1, 0.7) : 0,
      size = 2 ** (grow / 3);
    return [
      p("pack", "block", -1, -0.54, 0, [1.99, 0.31, 1.63]),
      ...seq(12, (i) =>
        p(
          "eggs." + i,
          "sphere",
          -1.92 + (i % 4) * 0.61,
          -0.12 + (0.4 - 0.4 * stagger(Math.floor(i / 4), 3, u)),
          Math.floor(i / 4) * 0.6 - 0.61,
          [0.4 * size, 0.62 * size, 0.4 * size],
          0,
          stagger(Math.floor(i / 4), 3, u),
        ),
      ),
      p("scale", "scale", 1.64, 0.18, 0, 0.97, 0, true, {
        label: heavier
          ? raw < 1
            ? Math.round(state.values.m * (1 + grow)) + " g"
            : undefined
          : u < 1
            ? (state.values.n ? (state.values.N / state.values.n) * stepTime(Math.min(1, u * 1.12), 3) : 0)
                .toExponential(2)
                .replace("e+23", "×10²³")
            : undefined,
      }),
    ];
  }),
});
