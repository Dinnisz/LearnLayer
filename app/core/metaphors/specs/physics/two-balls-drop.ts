import { ramp } from "../../motion";
// OpenStax UP1 §4
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "two-balls-drop",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["two-balls-drop"],
  triggers: {
    pt: [
      "lançamento horizontal",
      "lançamento oblíquo",
      "tempo de queda",
      "projétil",
      "lançada horizontalmente",
      "lançado horizontalmente",
      "queda livre",
      "lançamento de projéteis",
      "largada do repouso",
      "chega primeiro ao solo",
      "atirada na horizontal",
      "atirado na horizontal",
      "lançada na horizontal",
      "lançado na horizontal",
      "velocidade horizontal",
      "cai de uma altura",
    ],
    en: [
      "horizontal launch",
      "projectile",
      "fall time",
      "thrown horizontally",
      "free fall",
      "launched horizontally",
      "horizontal velocity",
    ],
  },
  antiTriggers: { pt: ["órbitas", "resistência do ar"], en: ["orbits", "air drag"] },
  holds: ["Projectile motion"],
  neverFor: ["orbits,air drag"],
  parts: [
    { id: "moving", standsFor: "Range" },
    { id: "still", standsFor: "Height" },
    { id: "ground", standsFor: "Flight time" },
  ],
  mapping: [
    {
      part: "moving",
      param: "range",
    },
    {
      part: "still",
      param: "h",
    },
    {
      part: "ground",
      param: "time",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Air drag changes the motion." },
    {
      id: "bound-2",
      text: "Assumes flat ground and constant gravity.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "launch", shows: "launch", sets: ["h", "v", "g", "angle"], seconds: 3 },
    { id: "faster", shows: "launch twice as fast: it lands at the same moment, twice as far", sets: [], seconds: 3 },
  ],
  params: {
    h: param("length", "m", "h", 5, 1e-8, 1e30, false),
    v: param("speed", "m/s", "v0", 4, 0, 1e30, false),
    g: param("dimensionless", "m/s²", "g", 9.81, 1e-8, 1e30, false),
    angle: param("angle", "°", "θ", 0, 0, 90, false),
    time: param("time", "s", "t", 0, 0, 1e30, true),
    range: param("length", "m", "R", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const y = v.v * Math.sin((v.angle * pi) / 180),
      time = (y + Math.sqrt(y * y + 2 * v.g * v.h)) / v.g;
    return { time, range: time * v.v * Math.cos((v.angle * pi) / 180) };
  },
  ...compose(
    (state, action, _u, u) => {
      const v = state.values,
        vy = v.v * Math.sin((v.angle * pi) / 180);
      const norm = v.h + vy ** 2 / (2 * v.g);
      const y = (t: number) => -1 + (2 * (v.h + vy * v.time * t - (v.g * (v.time * t) ** 2) / 2)) / norm;
      const drop = Math.max(-1, -1 + (2 * (v.h - (v.g * (v.time * u) ** 2) / 2)) / norm);

      // faster: the fall time does not depend on the horizontal speed, so with twice v0 the ball covers twice the
      // range in the same time; the faint ball keeps the first speed at half the scale.
      const faster = action === "faster",
        reach = 3.68,
        slow = faster ? 0.5 : 1;
      return [
        p("moving.cueSlow", "sphere", -1.56 + reach * slow * u, y(u), 0, 0.41, 0, faster ? ramp(u, 0, 0.08) : 0, {
          look: "faint",
        }),
        p("moving", "sphere", -1.56 + reach * u, y(u), 0, 0.41),
        p("still", "sphere", -2.19, drop, 0, 0.41),
        p("ground", "block", 0, -1.36, 0, [4, 0.14, 1]),
        ...seq(12, (i) =>
          p("moving." + i, "sphere", -1.56 + (3.68 * i) / 12, y(i / 12), 0, 0.062, 0, ramp(u, i / 12, (i + 1) / 12)),
        ),
      ];
    },
    () => ({ yaw: 0, pitch: 0.27 }),
  ),
});
