// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { taylorCoefficients } from "../../../illustrations/animated/calculus";
export default spec({
  id: "car-prediction-taylor",
  version: 1,
  tier: "Q",
  source: "OpenStax Calculus 1–3",
  titleKey: "metaphor.car-prediction-taylor.title",
  areas: ["math", "calculus"],
  concepts: ["car-prediction-taylor"],
  triggers: {
    pt: ["polinómio de taylor", "maclaurin", "série de taylor"],
    en: ["taylor polynomial", "maclaurin", "taylor series"],
  },
  antiTriggers: { pt: ["fourier"], en: ["fourier"] },
  holds: ["Taylor approximation"],
  neverFor: ["fourier"],
  parts: [
    { id: "car", labelKey: "metaphor.car-prediction-taylor.car.thing", standsFor: "Point" },
    { id: "track", labelKey: "metaphor.car-prediction-taylor.track.thing", standsFor: "Prediction" },
    { id: "arrow", labelKey: "metaphor.car-prediction-taylor.arrow.thing", standsFor: "Order" },
  ],
  mapping: [
    {
      thingKey: "metaphor.car-prediction-taylor.car.thing",
      conceptKey: "metaphor.car-prediction-taylor.car.concept",
      param: "x",
    },
    {
      thingKey: "metaphor.car-prediction-taylor.track.thing",
      conceptKey: "metaphor.car-prediction-taylor.track.concept",
      param: "value",
    },
    {
      thingKey: "metaphor.car-prediction-taylor.arrow.thing",
      conceptKey: "metaphor.car-prediction-taylor.arrow.concept",
      param: "n",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Predictions can fail far away.",
      cardKey: "metaphor.car-prediction-taylor.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Some series have finite radius.",
      cardKey: "metaphor.car-prediction-taylor.breaks.bound-2.card",
    },
  ],
  variants: ["exp", "sin"],
  actions: [{ id: "predict", shows: "predict", sets: ["n", "x"], seconds: 3 }],
  params: {
    n: param("count", "", "n", 3, 0, 12, false),
    x: param("dimensionless", "", "x", 1, -5, 5, false),
    value: param("dimensionless", "", "value", -1e30, -1e30, 1e30, true),
  },
  calculate: (v, mode) => ({ value: taylorCoefficients(mode, v.n)?.reduceRight((sum, c) => sum * v.x + c, 0) ?? NaN }),
  ...compose((_state, _a, u) => {
    return [
      p("car", "cart", -2 + 2 * u, -0.77, 0, 0.89),
      p("arrow", "arrow", 1.18, -0.42, 0, 0.93, 0.34),
      ...seq(19, (i) => p("track." + i, "sphere", i / 4 - 2.25, -1.24 + 0.023 * Math.max(0, i - 8) ** 2, 0, 0.12)),
    ];
  }),
});
