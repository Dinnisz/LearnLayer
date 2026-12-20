// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { PlottedFunction } from "../../../illustrations/animated/figureCanvas";
import { integral } from "../../../illustrations/animated/calculus";
export default spec({
  id: "speedometer-odometer",
  version: 1,
  tier: "Q",
  source: "OpenStax Calculus 1–3",
  titleKey: "metaphor.speedometer-odometer.title",
  areas: ["math", "calculus"],
  concepts: ["speedometer-odometer"],
  triggers: {
    pt: ["teorema fundamental do cálculo", "velocidade instantânea", "deslocamento total"],
    en: ["fundamental theorem of calculus", "instantaneous speed", "net displacement"],
  },
  antiTriggers: { pt: ["derivada parcial"], en: ["partial derivative"] },
  holds: ["Fundamental theorem of calculus"],
  neverFor: ["partial derivative"],
  parts: [
    { id: "dial", labelKey: "metaphor.speedometer-odometer.dial.thing", standsFor: "Speed" },
    { id: "length", labelKey: "metaphor.speedometer-odometer.length.thing", standsFor: "Displacement" },
    { id: "road", labelKey: "metaphor.speedometer-odometer.road.thing", standsFor: "End time" },
  ],
  mapping: [
    {
      thingKey: "metaphor.speedometer-odometer.dial.thing",
      conceptKey: "metaphor.speedometer-odometer.dial.concept",
      param: "speed",
    },
    {
      thingKey: "metaphor.speedometer-odometer.length.thing",
      conceptKey: "metaphor.speedometer-odometer.length.concept",
      param: "distance",
    },
    {
      thingKey: "metaphor.speedometer-odometer.road.thing",
      conceptKey: "metaphor.speedometer-odometer.road.concept",
      param: "b",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "An odometer adds distance even when the car reverses. Displacement can decrease.",
      cardKey: "metaphor.speedometer-odometer.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Speedometers omit the sign.",
      cardKey: "metaphor.speedometer-odometer.breaks.bound-2.card",
    },
  ],
  variants: ["linearSpeed"],
  actions: [{ id: "drive", shows: "drive", sets: ["a", "b"], seconds: 3 }],
  params: {
    a: param("time", "s", "a", 0, 0, 1e30, false),
    b: param("time", "s", "b", 4, 0, 1e30, false),
    speed: param("speed", "m/s", "v", 0, 0, 1e30, true),
    distance: param("length", "m", "x", -1e30, -1e30, 1e30, true),
  },
  calculate: (v, _mode) => {
    const f = PlottedFunction.make("2*x")!;
    return { speed: f.value(v.b), distance: integral(f, v.a, v.b) ?? NaN };
  },
  ...compose((state, _a, u) => {
    return [
      p("dial", "gauge", -1.26, 0.11, 0, 1.3, -1.7 * u),
      p("length", "count", 1.24, 0.15, 0, 1.17, 0, true, {
        label:
          u < 1
            ? ((state.values.a + u * (state.values.b - state.values.a)) ** 2 - state.values.a ** 2).toFixed(2) + " m"
            : undefined,
        display:
          state.readouts.distance &&
          Number.isInteger(state.values.distance) &&
          state.values.distance >= 0 &&
          state.values.distance < 1000
            ? String(state.values.distance)
            : "",
      }),
      p("road", "road", 0, -1.18, -0.21, 1.83),
    ];
  }),
});
