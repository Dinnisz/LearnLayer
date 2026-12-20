// OpenStax UP3 §1
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "marching-band-refraction",
  version: 1,
  tier: "Q",
  source: "OpenStax UP3 §1",
  titleKey: "metaphor.marching-band-refraction.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["marching-band-refraction"],
  triggers: {
    pt: ["refração", "lei de snell", "reflexão total"],
    en: ["refraction", "snell", "total internal reflection"],
  },
  antiTriggers: { pt: ["lente", "lentes"], en: ["lens", "lenses"] },
  holds: ["Snell law"],
  neverFor: ["lens,lenses"],
  parts: [
    { id: "row", labelKey: "metaphor.marching-band-refraction.row.thing", standsFor: "Wavefront" },
    { id: "road", labelKey: "metaphor.marching-band-refraction.road.thing", standsFor: "First medium" },
    { id: "sand", labelKey: "metaphor.marching-band-refraction.sand.thing", standsFor: "Second medium" },
  ],
  mapping: [
    {
      thingKey: "metaphor.marching-band-refraction.row.thing",
      conceptKey: "metaphor.marching-band-refraction.row.concept",
      param: "refracted",
    },
    {
      thingKey: "metaphor.marching-band-refraction.road.thing",
      conceptKey: "metaphor.marching-band-refraction.road.concept",
      param: "n1",
    },
    {
      thingKey: "metaphor.marching-band-refraction.sand.thing",
      conceptKey: "metaphor.marching-band-refraction.sand.concept",
      param: "n2",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Light is not slowed by friction.",
      cardKey: "metaphor.marching-band-refraction.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Frequency stays constant.",
      cardKey: "metaphor.marching-band-refraction.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "cross", shows: "cross", sets: ["n1", "n2", "angle"], seconds: 3 }],
  params: {
    n1: param("dimensionless", "", "n1", 1, 1e-9, 1e30, false),
    n2: param("dimensionless", "", "n2", 1.5, 1e-9, 1e30, false),
    angle: param("angle", "°", "θ1", 55, 0, 90, false),
    refracted: param("angle", "°", "θ2", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ refracted: (Math.asin((v.n1 / v.n2) * Math.sin((v.angle * pi) / 180)) * 180) / pi }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const angle = (((1 - u) * v.angle + u * (v.refracted ?? 0)) * pi) / 180;
    return [
      p("road", "block", 0, -0.76, -1, [3.6, 0.1, 1.65]),
      p("sand", "block", 0, -0.76, 1, [3.6, 0.1, 1.65], 0, true, { look: "faint" }),
      ...seq(6, (i) =>
        p(
          "row." + i,
          "person",
          (i - 2.5) * 0.69 * Math.cos(angle) + u - 0.5,
          -0.05,
          (i - 2.5) * 0.69 * Math.sin(angle) + 1.55 * u - 0.79,
          0.78,
          [0, angle, 0],
          true,
          { pose: "walk" },
        ),
      ),
    ];
  }),
});
