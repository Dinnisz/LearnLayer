import { ramp } from "../../motion";
// OpenStax UP1 §4
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "two-balls-drop",
  version: 1,
  tier: "Q",
  source: "OpenStax UP1 §4",
  titleKey: "metaphor.two-balls-drop.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["two-balls-drop"],
  triggers: {
    pt: ["lançamento horizontal", "lançamento oblíquo", "tempo de queda", "projétil"],
    en: ["horizontal launch", "projectile", "fall time"],
  },
  antiTriggers: { pt: ["órbitas", "resistência do ar"], en: ["orbits", "air drag"] },
  holds: ["Projectile motion"],
  neverFor: ["orbits,air drag"],
  parts: [
    { id: "moving", labelKey: "metaphor.two-balls-drop.moving.thing", standsFor: "Range" },
    { id: "still", labelKey: "metaphor.two-balls-drop.still.thing", standsFor: "Height" },
    { id: "ground", labelKey: "metaphor.two-balls-drop.ground.thing", standsFor: "Flight time" },
  ],
  mapping: [
    {
      thingKey: "metaphor.two-balls-drop.moving.thing",
      conceptKey: "metaphor.two-balls-drop.moving.concept",
      param: "range",
    },
    {
      thingKey: "metaphor.two-balls-drop.still.thing",
      conceptKey: "metaphor.two-balls-drop.still.concept",
      param: "h",
    },
    {
      thingKey: "metaphor.two-balls-drop.ground.thing",
      conceptKey: "metaphor.two-balls-drop.ground.concept",
      param: "time",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Air drag changes the motion.", cardKey: "metaphor.two-balls-drop.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Assumes flat ground and constant gravity.",
      cardKey: "metaphor.two-balls-drop.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "launch", shows: "launch", sets: ["h", "v", "g", "angle"], seconds: 3 }],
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
  ...compose((state, _a, _u, u) => {
    const v = state.values,
      vy = v.v * Math.sin((v.angle * pi) / 180);
    const norm = v.h + vy ** 2 / (2 * v.g);
    const y = (t: number) => -1 + (2 * (v.h + vy * v.time * t - (v.g * (v.time * t) ** 2) / 2)) / norm;
    const drop = Math.max(-1, -1 + (2 * (v.h - (v.g * (v.time * u) ** 2) / 2)) / norm);

    return [
      p("moving", "sphere", -1.56 + 3.68 * u, y(u), 0, 0.41),
      p("still", "sphere", -2.19, drop, 0, 0.41),
      p("ground", "block", 0, -1.36, 0, [4, 0.14, 1]),
      ...seq(12, (i) =>
        p("moving." + i, "sphere", -1.56 + (3.68 * i) / 12, y(i / 12), 0, 0.062, 0, ramp(u, i / 12, (i + 1) / 12)),
      ),
    ];
  }),
});
