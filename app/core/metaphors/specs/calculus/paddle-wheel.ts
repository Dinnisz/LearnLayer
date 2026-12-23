import { ramp, pulse } from "../../motion";
// OpenStax Calculus 3 §6.7
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { Params } from "../../../illustrations/animated/figureCanvas";
import { field3D, divergenceCurl } from "../../../illustrations/animated/field3D";
export default spec({
  id: "paddle-wheel",
  version: 1,
  tier: "Q",

  areas: ["math", "physicsChemistry", "calculus"],
  concepts: ["curl", "circulation", "irrotational", "stokes-intuition"],
  triggers: {
    pt: [
      "rotacional",
      "circulação do campo",
      "stokes",
      "irrotacional",
      "rotacional do campo",
      "campo conservativo",
      "rot f",
    ],
    en: ["curl", "stokes", "irrotational"],
  },
  antiTriggers: { pt: ["divergência", "campo escalar"], en: ["divergence", "scalar field"] },
  holds: ["Local curl and circulation"],
  neverFor: ["divergence,scalar field"],
  parts: [
    { id: "wheel", standsFor: "Spin" },
    { id: "river", standsFor: "Field" },
    { id: "axisArrow", standsFor: "Curl" },
    { id: "probePoint", standsFor: "Point" },
  ],
  mapping: [
    {
      part: "wheel",
      param: "omega",
    },
    { part: "river", param: null },
    {
      part: "axisArrow",
      param: "curl",
    },
    {
      part: "probePoint",
      param: null,
    },
  ],
  breaks: [
    {
      id: "finite-wheel",
      text: "A finite wheel averages nearby motion",
    },
    {
      id: "not-a-fluid",
      text: "An electric field is not flowing water",
    },
  ],
  variants: ["rotation", "expansion"],
  actions: [
    { id: "drop", shows: "drop", sets: ["x", "y", "z", "wheelSize"], seconds: 3 },
    { id: "move", shows: "move", sets: ["x", "y", "z", "wheelSize"], seconds: 3 },
    { id: "tiltAxis", shows: "tilt axis", sets: ["x", "y", "z", "wheelSize"], seconds: 3 },
    { id: "compare", shows: "compare", sets: ["x", "y", "z", "wheelSize"], seconds: 3 },
  ],
  params: {
    x: param("dimensionless", "", "x", 0, -100, 1e30, false),
    y: param("dimensionless", "", "y", 0, -100, 1e30, false),
    z: param("dimensionless", "", "z", 0, -100, 1e30, false),
    wheelSize: param("dimensionless", "", "wheelSize", 1, 0.2, 1.4, false),
    curl: param("dimensionless", "s⁻¹", "rot", -1e8, -1e8, 1e30, true),
    omega: param("dimensionless", "rad/s", "ω", -1e8, -1e8, 1e30, true),
  },
  calculate: (v, mode) => {
    const field = field3D(new Params({ type: "vectorField3D", params: { field: mode } }))!;
    const curl = divergenceCurl(field, v.x, v.y, v.z)?.curl[2] ?? NaN;
    return { curl, omega: curl / 2 };
  },
  ...compose((state, a, u) => {
    const v = state.values;
    const mode = state.variant;
    const x = a === "move" ? u : a === "compare" ? -1 : 0,
      spin = 3 * (a === "drop" ? ramp(u, 0.32, 1) : a === "tiltAxis" ? Math.sin((u * pi) / 2) : u) * v.omega;
    return [
      p("wheel", "wheel", x, 0, a === "drop" ? 1 - ramp(u, 0, 0.45) : 0, v.wheelSize, [
        0,
        a === "tiltAxis" ? (u * pi) / 2 : 0,
        spin,
      ]),
      p("wheel.other", "wheel", 1.15, 0, 0, 0.72, spin, a === "compare" ? ramp(u, 0.06, 0.34) : 0),
      p("axisArrow", "arrow", x, 0, 0.82, 0.77, [0, -pi / 2 + (a === "tiltAxis" ? (pulse(u) * pi) / 3 : 0), 0]),
      p("probePoint", "sphere", x, 0, 0.12, 0.19),
      ...seq(24, (i) => {
        const X = (i % 6) - 2.5,
          Y = Math.floor(i / 6) - 1.5;
        return p(
          "river." + i,
          "arrow",
          X,
          Y,
          -0.45,
          0.14 * Math.hypot(X, Y),
          Math.atan2(Y, X) + (mode === "rotation" ? pi / 2 : 0),
        );
      }),
    ];
  }),
});
