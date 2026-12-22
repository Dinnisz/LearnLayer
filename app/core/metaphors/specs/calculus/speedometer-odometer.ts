// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { PlottedFunction } from "../../../illustrations/animated/figureCanvas";
import { integral } from "../../../illustrations/animated/calculus";
export default spec({
  id: "speedometer-odometer",
  version: 1,
  tier: "Q",

  areas: ["math", "calculus"],
  concepts: ["speedometer-odometer"],
  triggers: {
    pt: [
      "teorema fundamental do cálculo",
      "velocidade instantânea",
      "deslocamento total",
      "distância percorrida",
      "integral da velocidade",
      "integral definido",
      "distância percorre",
      "espaço percorrido",
      "deslocamento",
    ],
    en: [
      "fundamental theorem of calculus",
      "instantaneous speed",
      "net displacement",
      "distance travelled",
      "integral of the velocity",
      "definite integral",
      "displacement",
    ],
  },
  antiTriggers: { pt: ["derivada parcial"], en: ["partial derivative"] },
  holds: ["Fundamental theorem of calculus"],
  neverFor: ["partial derivative"],
  parts: [
    { id: "dial", standsFor: "Speed" },
    { id: "length", standsFor: "Displacement" },
    { id: "road", standsFor: "End time" },
  ],
  mapping: [
    {
      part: "dial",
      param: "speed",
    },
    {
      part: "length",
      param: "distance",
    },
    {
      part: "road",
      param: "b",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "An odometer adds distance even when the car reverses. Displacement can decrease.",
    },
    {
      id: "bound-2",
      text: "Speedometers omit the sign.",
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
  ...compose(
    (state, _a, u) => {
      return [
        p("dial", "gauge", -1.26, 0.11, 0, 1.3, -1.7 * u),
        p("length", "count", 1.24, 0.15, 0, 1.17, 0, true, {
          label:
            // Counted only for the exercise's own law; as an illustration the counter carries no digits.
            u < 1 && state.readouts.distance
              ? ((state.values.a + u * (state.values.b - state.values.a)) ** 2 - state.values.a ** 2).toLocaleString(
                  state.locale ?? "pt-PT",
                  { maximumFractionDigits: 2 },
                ) + " m"
              : undefined,
          display: "",
        }),
        p("road", "road", 0, -1.18, -0.21, 1.83),
      ];
    },
    () => ({ yaw: 0, pitch: 0.27 }),
  ),
});
