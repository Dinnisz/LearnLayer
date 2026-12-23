import { stagger, pulse, ramp } from "../../motion";
// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "sieve-osmosis",
  version: 1,
  tier: "I",

  areas: ["biologyGeology", "biology"],
  concepts: ["sieve-osmosis"],
  triggers: {
    pt: [
      "osmose",
      "membrana semipermeável",
      "meio hipertónico",
      "osmótica",
      "osmótico",
      "hipotónico",
      "hipertónica",
      "isotónico",
    ],
    en: ["osmosis", "semipermeable membrane", "hypertonic", "hypotonic"],
  },
  antiTriggers: { pt: ["potencial hídrico"], en: ["water potential"] },
  holds: ["Osmosis"],
  neverFor: ["water potential"],
  parts: [
    { id: "water", standsFor: "Water" },
    { id: "mesh", standsFor: "Membrane" },
    { id: "solute", standsFor: "Solute" },
  ],
  mapping: [
    { part: "water", param: null },
    { part: "mesh", param: null },
    {
      part: "solute",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Net movement favours the more concentrated side.",
    },
    {
      id: "bound-2",
      text: "Membranes are selective beyond size.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "diffuse", shows: "diffuse", sets: [], seconds: 3 },
    {
      id: "flip",
      shows: "add more solute on the other side: the water crosses back",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, action, raw) => {
    // flip: nine solute grains drop into the left cup, now the more concentrated side, and the water crosses back to it.
    const flip = action === "flip",
      u = flip ? 1 : raw,
      back = flip ? ramp(raw, 0.35, 1) : 0,
      // The grains try the mesh and bounce back while the water waits (shot 2); then the water crosses (shots 3 and 4).
      cross = ramp(u, 0.36, 0.84);
    return [
      ...seq(9, (i) =>
        p(
          "solute.cueLeft" + i,
          "sphere",
          -1.62 + (i % 3) * 0.5,
          -0.77 + 1.6 * (1 - ramp(raw, 0.03 * i, 0.2 + 0.03 * i)),
          Math.floor(i / 3) * 0.5 - 0.5,
          0.35,
          0,
          flip ? ramp(raw, 0.03 * i, 0.06 + 0.03 * i) : 0,
        ),
      ),
      p("mesh", "grid", 0, 0, 0, 1.21, [0, 0, pi / 2]),
      ...seq(2, (i) =>
        p("mesh.cup" + i, "block", i ? 1.09 : -1.09, 0, 0, [1.49, 1.84, 1.69], 0, true, { look: "faint" }),
      ),
      ...seq(9, (i) =>
        p(
          "water." + i,
          "sphere",
          -1.64 + 2.12 * stagger(i % 3, 3, cross, 0.48) * (1 - stagger(2 - (i % 3), 3, back, 0.48)) + (i % 3) * 0.51,
          Math.sin(i) * 0.56,
          Math.cos(i) * 0.66,
          0.19,
        ),
      ),
      ...seq(6, (i) =>
        p(
          "solute." + i,
          "sphere",
          0.62 - 0.45 * pulse(u, 0.14, 0.4) + (i % 3) * 0.55,
          -0.77,
          Math.floor(i / 3) * 0.64 - 0.37,
          0.35,
        ),
      ),
    ];
  }),
});
