import { phase, ramp, pulse } from "../../motion";
// OpenStax Chemistry 2e §12
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "dodgem-collisions",
  version: 1,
  tier: "I",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["dodgem-collisions"],
  triggers: {
    pt: [
      "teoria das colisões",
      "colisões eficazes",
      "superfície de contacto",
      "rapidez de uma reação",
      "velocidade de reação",
      "colisão eficaz",
      "rapidez da reação",
    ],
    en: ["collision theory", "effective collisions", "rate of reaction"],
  },
  antiTriggers: { pt: ["lei de velocidade"], en: ["rate law"] },
  holds: ["Collision theory"],
  neverFor: ["rate law"],
  parts: [
    { id: "cart", standsFor: "Reactants" },
    { id: "arena", standsFor: "Medium" },
  ],
  mapping: [
    {
      part: "cart",
      param: null,
    },
    {
      part: "arena",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Molecules have no drivers." },
    {
      id: "bound-2",
      text: "Only some collisions reach activation energy.",
    },
  ],
  variants: ["standard"],
  actions: [
    {
      id: "collide",
      phases: [0, 0.33, 0.5, 0.72, 0.83, 1],
      camera: { focus: "cart.0", dolly: 0.085, orbit: 5 },
      shows: "collide",
      sets: [],
      seconds: 3,
    },
    {
      id: "hotter",
      camera: { focus: "cart.0", dolly: 0.085, orbit: 5 },
      shows: "heat the arena: faster carts meet more often and harder",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, action, u) => {
    // hotter: three meetings instead of one (contact at sin = 1), then the carts settle where collide ends.
    const hotter = action === "hotter",
      swing = 1.085 - 0.785 * (1 - Math.abs(Math.sin(3 * pi * u)));
    const approach = hotter
      ? swing + (1 - swing) * ramp(u, 0.88, 1)
      : 1.085 * ramp(u, 0, 0.25) -
        0.865 * ramp(u, 0.25, 0.49) +
        0.78 * phase(u, 0.49, 0.79) ** 2 +
        0.087 * pulse(u, 0.79, 0.91);
    return [
      ...seq(2, (i) =>
        p(
          "cart." + i,
          "cart",
          (i ? 1 : -1) * (2.08 - 1.24 * approach),
          0,
          (i ? 1 : -1) * 0.39 * pulse(u, 0, 0.54),
          0.87,
          [0, i * pi, 0],
        ),
      ),
      p("arena", "block", 0, -0.57, 0, [4.44, 0.15, 1.93]),
    ];
  }),
});
