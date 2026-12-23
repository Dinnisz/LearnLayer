import { ramp, pulse } from "../../motion";
// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import type { Point } from "../../types";

// The lock shows its keyhole to the key and to the student, and the key travels straight into it.
const face = 0.96,
  at: Point = [0.92, 0.31, 0];
/** Where a key is with its middle `far` in front of the keyhole, along the way in. */
const before = (far: number, up = 0): Point => [
  at[0] - (0.51 + far) * Math.sin(face),
  0 + up,
  (0.51 + far) * Math.cos(face),
];
/** The key pointing at the lock, turned by `turn` about its own shaft (as the renderer's x, y, z angles). */
function along(turn: number): Point {
  const yaw = Math.PI / 2 - face,
    [s, c] = [Math.sin(yaw), Math.cos(yaw)];
  return [
    Math.atan2(Math.sin(turn), c * Math.cos(turn)),
    Math.asin(s * Math.cos(turn)),
    Math.atan2(-s * Math.sin(turn), c),
  ];
}
export default spec({
  id: "lock-key-enzyme",
  version: 1,
  tier: "I",

  areas: ["biologyGeology", "biology"],
  concepts: ["lock-key-enzyme"],
  triggers: {
    pt: [
      "enzima",
      "enzimas",
      "substrato",
      "centro ativo",
      "inibição competitiva",
      "enzimática",
      "especificidade",
      "complexo enzima-substrato",
      "lactase",
      "amilase",
    ],
    en: ["enzyme", "substrate", "active site", "competitive inhibition", "enzymatic", "specificity"],
  },
  antiTriggers: { pt: ["michaelis menten"], en: ["michaelis menten"] },
  holds: ["Enzyme specificity"],
  neverFor: ["michaelis menten"],
  parts: [
    { id: "key", standsFor: "Substrate" },
    { id: "lock", standsFor: "Enzyme" },
  ],
  mapping: [
    { part: "key", param: null },
    {
      part: "lock",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Induced fit changes shape." },
    {
      id: "bound-2",
      text: "Temperature and pH affect structure.",
    },
  ],
  variants: ["fit", "blocked"],
  actions: [
    {
      id: "fit",
      phases: [0, 0.42, 0.56, 0.72, 1],
      camera: { focus: "key", dolly: 0.085, orbit: 5 },
      shows: "fit",
      sets: [],
      seconds: 3,
    },
    {
      id: "inhibitor",
      phases: [0, 0.35, 0.7, 1],
      camera: { focus: "key", dolly: 0.085, orbit: 5 },
      shows: "an inhibitor takes the active site: the substrate cannot fit, nothing is made",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose(
    (state, action, u) => {
      const blocking = action === "inhibitor",
        mode = blocking ? "blocked" : state.variant,
        hug = mode === "fit" ? pulse(u, 0.6, 0.95) : 0;
      // The substrate goes into the active site; with another shape, or with the site taken, it stops at the door.
      const away = blocking
        ? 2.7 - 0.66 * ramp(u, 0.4, 0.8)
        : 2.7 - (mode === "blocked" ? 1.7 : 2.3) * ramp(u, 0, 0.45);
      const down = ramp(u, 0, 0.2),
        into = ramp(u, 0.18, 0.36);
      return [
        // The inhibitor comes from above, in front of the door, and takes the active site.
        p(
          "lock.cueInhibitor",
          "key",
          ...before(1.3 - 1.05 * into, 1.7 * (1 - down)),
          0.78,
          along(0),
          blocking ? ramp(u, 0, 0.08) : 0,
        ),
        // Induced fit: with the substrate inside, the active site closes round it (the lock narrows and grows a little
        // taller), then lets go once the product leaves.
        p("lock", "lock", ...at, [1.71 * (1 - 0.1 * hug), 1.71 * (1 + 0.06 * hug), 1.71], [0, -face, 0]),
        p("key", "key", ...before(away), 0.97, along(mode === "fit" ? 1.25 * pulse(u, 0.45, 0.86) : 0)),
        p(
          "lock.cueProduct",
          "sphere",
          1.1 + 0.95 * ramp(u, 0.58, 1),
          -0.05 - 0.55 * ramp(u, 0.58, 1),
          1.05,
          0.36,
          0,
          mode === "fit" ? pulse(u, 0.55, 1) : 0,
          { focused: true },
        ),
      ];
    },
    () => ({ yaw: -0.3, pitch: 0.27 }),
  ),
});
