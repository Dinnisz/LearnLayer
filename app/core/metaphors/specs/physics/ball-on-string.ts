import { ramp } from "../../motion";
// OpenStax UP1 §6
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "ball-on-string",
  version: 1,
  tier: "Q",
  source: "OpenStax UP1 §6",
  titleKey: "metaphor.ball-on-string.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["ball-on-string"],
  triggers: {
    pt: ["força centrípeta", "aceleração centrípeta", "movimento circular"],
    en: ["centripetal force", "centripetal acceleration", "circular motion"],
  },
  antiTriggers: { pt: ["órbita elíptica"], en: ["elliptical orbit"] },
  holds: ["Centripetal force"],
  neverFor: ["elliptical orbit"],
  parts: [
    { id: "ball", labelKey: "metaphor.ball-on-string.ball.thing", standsFor: "Speed" },
    { id: "cord", labelKey: "metaphor.ball-on-string.cord.thing", standsFor: "Force" },
    { id: "centre", labelKey: "metaphor.ball-on-string.centre.thing", standsFor: "Radius" },
  ],
  mapping: [
    { thingKey: "metaphor.ball-on-string.ball.thing", conceptKey: "metaphor.ball-on-string.ball.concept", param: "v" },
    {
      thingKey: "metaphor.ball-on-string.cord.thing",
      conceptKey: "metaphor.ball-on-string.cord.concept",
      param: "force",
    },
    {
      thingKey: "metaphor.ball-on-string.centre.thing",
      conceptKey: "metaphor.ball-on-string.centre.concept",
      param: "r",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "No outward force in an inertial frame.",
      cardKey: "metaphor.ball-on-string.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Weight omitted.", cardKey: "metaphor.ball-on-string.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "cut", phases: [0, 0.34, 0.66, 0.72, 0.84, 1], shows: "cut", sets: ["m", "v", "r"], seconds: 3 }],
  params: {
    m: param("dimensionless", "kg", "m", 1, 1e-10, 1e30, false),
    v: param("speed", "m/s", "v", 4, 0, 1e30, false),
    r: param("length", "m", "r", 2, 1e-10, 1e30, false),
    force: param("dimensionless", "N", "F", 0, 0, 1e30, true),
    acceleration: param("dimensionless", "m/s²", "a", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ force: (v.m * v.v ** 2) / v.r, acceleration: v.v ** 2 / v.r }),
  ...compose((_state, _a, u) => {
    const angle = Math.min(0.75, u) * 2 * pi,
      x = 1.28 * Math.cos(angle) + Math.max(0, u - 0.75) * 8,
      y = 1.28 * Math.sin(angle);
    return [
      p("ball", "sphere", x, y, 0, 0.42),
      p("centre", "anchor", 0, 0, 0, 0.37),
      // The circle the ball keeps to while the cord holds it: once cut, the ball leaves along its tangent.
      p("centre.orbit", "rim", 0, 0, 0, 1.28, 0, 1 - 0.55 * ramp(u, 0.76, 1), { look: "faint" }),
      p("cord", "block", x / 2, y / 2, 0, [0.95, 0.04, 0.04], angle, 1 - ramp(u, 0.7, 0.76)),
      p("ball.velocity", "arrow", 1, -1.28, 0, 0.91, 0, ramp(u, 0.75, 0.88)),
    ];
  }),
});
