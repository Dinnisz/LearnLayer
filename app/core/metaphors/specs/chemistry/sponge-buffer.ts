import { ramp, pulse } from "../../motion";
// OpenStax Chemistry 2e §14
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "sponge-buffer",
  version: 1,
  tier: "I",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["sponge-buffer"],
  triggers: { pt: ["solução tampão", "capacidade tampão"], en: ["buffer solution", "buffer capacity"] },
  antiTriggers: { pt: ["calcula o ph", "titulação"], en: ["calculate ph", "titration"] },
  holds: ["Buffer capacity"],
  neverFor: ["calculate ph,titration"],
  parts: [
    { id: "sponge", standsFor: "Buffer" },
    { id: "acid", standsFor: "Acid" },
  ],
  mapping: [
    {
      part: "sponge",
      param: null,
    },
    { part: "acid", param: null },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Buffering involves chemical equilibria.",
    },
    { id: "bound-2", text: "pH still changes slightly." },
  ],
  variants: ["standard"],
  actions: [{ id: "absorb", shows: "absorb", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("sponge", "block", 0, -0.71, 0, [2.6, 0.68 + ramp(u, 0.21, 0.65) * 0.36, 1.85]),
      ...seq(15, (i) =>
        p("sponge.pore" + i, "sphere", ((i % 5) - 2) * 0.61, -0.97 + Math.floor(i / 5) * 0.24, 1.1, 0.12, 0, true, {
          // The pores are what hold the acid: the one blue detail, so the sponge itself stays white.
          look: "accentFaint",
        }),
      ),
      p(
        "acid.cueDrop",
        "sphere",
        1.4 + 0.5 * ramp(u, 0.55, 0.85),
        1.4 - 2.7 * ramp(u, 0.49, 0.97),
        0,
        0.22,
        0,
        pulse(u, 0.44, 1),
        { focused: true },
      ),
      p("acid", "drops", 0, 1.51 - 0.95 * ramp(u, 0, 0.4), 0, 0.94, 0, true, { focused: true }),
    ];
  }),
});
