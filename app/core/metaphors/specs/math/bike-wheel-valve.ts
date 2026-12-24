import { ramp } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "bike-wheel-valve",
  version: 1,
  tier: "Q",

  areas: ["math"],
  concepts: ["bike-wheel-valve"],
  triggers: {
    pt: [
      "círculo trigonométrico",
      "radiano",
      "seno de um ângulo",
      "cosseno",
      "circunferência trigonométrica",
      "seno e cosseno",
      "equação trigonométrica",
      "equações trigonométricas",
      "ângulo em radianos",
      "valor de cos",
      "valor de sen",
    ],
    en: [
      "unit circle",
      "trigonometric equation",
      "trigonometric values",
      "radians",
      "sine",
      "cosine",
      "sine and cosine",
    ],
  },
  antiTriggers: { pt: ["identidades trigonométricas"], en: ["trigonometric identities"] },
  holds: ["Unit circle and radians"],
  neverFor: ["trigonometric identities"],
  parts: [
    { id: "valve", standsFor: "Angle" },
    { id: "vertical", standsFor: "Sine" },
    { id: "horizontal", standsFor: "Cosine" },
    { id: "wheel", standsFor: "Circle" },
  ],
  mapping: [
    {
      part: "valve",
      param: "angle",
    },
    {
      part: "vertical",
      param: "sine",
    },
    {
      part: "horizontal",
      param: "cosine",
    },
    {
      part: "wheel",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "A rolling wheel traces a cycloid.",
    },
    { id: "bound-2", text: "Tangent requires another line." },
  ],
  variants: ["standard"],
  actions: [
    { id: "turn", camera: { focus: "valve", dolly: 0.085, orbit: 5 }, shows: "turn", sets: ["angle"], seconds: 3 },
  ],
  params: {
    angle: param("angle", "°", "θ", 53, -3600, 3600, false),
    sine: param("dimensionless", "", "sine", -1, -1, 1, true),
    cosine: param("dimensionless", "", "cosine", -1, -1, 1, true),
  },
  calculate: (v, _mode) => ({ sine: Math.sin((v.angle * pi) / 180), cosine: Math.cos((v.angle * pi) / 180) }),
  ...compose(
    (state, _a, u) => {
      const v = state.values;
      const t = (u * v.angle * pi) / 180,
        x = 1.52 * Math.cos(t),
        y = 1.52 * Math.sin(t);
      return [
        // The arc the valve has described so far, over the rim.
        p("valve.cueTrace", "angle", 0, 0, 0.3, 1, 0, ramp(u, 0, 0.1) * (1 - ramp(u, 0.91, 1)), {
          draw: u,
          path: Array.from({ length: 61 }, (_, i) => [
            1.52 * Math.cos((i * v.angle * pi) / 10800),
            1.52 * Math.sin((i * v.angle * pi) / 10800),
            0,
          ]),
          focused: true,
        }),
        p("wheel", "wheel", 0, 0, 0, 1.8, t),
        p("valve", "sphere", x, y, 0.23, 0.25),
        p("vertical", "block", x, y / 2, 0.2, [0.045, Math.abs(y) / 1.15, 0.04]),
        p("horizontal", "block", x / 2, 0, 0.2, [Math.abs(x) / 1.34, 0.045, 0.04]),
      ];
    },
    () => ({ yaw: -0.12, pitch: 0.27 }),
  ),
});
