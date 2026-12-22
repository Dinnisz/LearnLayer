import { ramp } from "../../motion";
// OpenStax UP1 §6
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "ball-on-string",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["ball-on-string"],
  triggers: {
    pt: ["força centrípeta", "aceleração centrípeta", "movimento circular", "circular uniforme", "presa a um fio"],
    en: ["centripetal force", "centripetal acceleration", "circular motion", "centripetal", "uniform circular motion"],
  },
  antiTriggers: { pt: ["órbita elíptica"], en: ["elliptical orbit"] },
  holds: ["Centripetal force"],
  neverFor: ["elliptical orbit"],
  parts: [
    { id: "ball", standsFor: "Speed" },
    { id: "cord", standsFor: "Force" },
    { id: "centre", standsFor: "Radius" },
  ],
  mapping: [
    { part: "ball", param: "v" },
    {
      part: "cord",
      param: "force",
    },
    {
      part: "centre",
      param: "r",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "No outward force in an inertial frame.",
    },
    { id: "bound-2", text: "Weight omitted." },
  ],
  variants: ["standard"],
  actions: [
    { id: "cut", phases: [0, 0.34, 0.66, 0.72, 0.84, 1], shows: "cut", sets: ["m", "v", "r"], seconds: 3 },
    {
      id: "faster",
      phases: [0, 0.3, 1],
      shows: "double the speed: the cord pulls four times as hard",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {
    m: param("dimensionless", "kg", "m", 1, 1e-10, 1e30, false),
    v: param("speed", "m/s", "v", 4, 0, 1e30, false),
    r: param("length", "m", "r", 2, 1e-10, 1e30, false),
    force: param("dimensionless", "N", "F", 0, 0, 1e30, true),
    acceleration: param("dimensionless", "m/s²", "a", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ force: (v.m * v.v ** 2) / v.r, acceleration: v.v ** 2 / v.r }),
  ...compose((state, action, eased, linear) => {
    const v = state.values;
    // faster: the speed ramps to twice over the first 30 % and the cord never breaks. The pull follows m v² / r.
    const faster = action === "faster",
      u = faster ? 0 : eased,
      s = faster ? 1 + ramp(linear, 0, 0.3) : 1,
      turns = linear < 0.3 ? linear + linear ** 2 / 0.6 : 2 * linear - 0.15,
      pull = (v.m * (s * v.v) ** 2) / v.r / ((v.m * v.v ** 2) / v.r),
      angle = faster ? turns * 2 * pi : Math.min(0.75, u) * 2 * pi,
      x = 1.28 * Math.cos(angle) + Math.max(0, u - 0.75) * 8,
      y = 1.28 * Math.sin(angle),
      reach = 0.18 * pull,
      inner = 1.28 - 0.26 - reach / 2,
      // Beside the cord, a little ahead of it, so the arrow never hides inside it.
      side = 0.26;
    return [
      p(
        "cord.cuePull",
        "arrow",
        inner * Math.cos(angle) - side * Math.sin(angle),
        inner * Math.sin(angle) + side * Math.cos(angle),
        0,
        reach,
        angle + pi,
        faster ? ramp(linear, 0, 0.1) : 0,
      ),
      p("ball", "sphere", x, y, 0, 0.42),
      p("centre", "anchor", 0, 0, 0, 0.37),
      // The circle the ball keeps to while the cord holds it: once cut, the ball leaves along its tangent.
      p("centre.orbit", "rim", 0, 0, 0, 1.28, 0, 1 - 0.55 * ramp(u, 0.76, 1), { look: "faint" }),
      p(
        "cord",
        "block",
        x / 2,
        y / 2,
        0,
        [0.95, 0.04 * Math.sqrt(pull), 0.04 * Math.sqrt(pull)],
        angle,
        1 - ramp(u, 0.7, 0.76),
      ),
      p("ball.velocity", "arrow", 1, -1.28, 0, 0.91, 0, ramp(u, 0.75, 0.88)),
    ];
  }),
});
