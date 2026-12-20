import { ramp, pulse } from "../../motion";
// OpenStax Chemistry 2e §14
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "sponge-buffer",
  version: 1,
  tier: "I",
  source: "OpenStax Chemistry 2e §14",
  titleKey: "metaphor.sponge-buffer.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["sponge-buffer"],
  triggers: { pt: ["solução tampão", "capacidade tampão"], en: ["buffer solution", "buffer capacity"] },
  antiTriggers: { pt: ["calcula o ph", "titulação"], en: ["calculate ph", "titration"] },
  holds: ["Buffer capacity"],
  neverFor: ["calculate ph,titration"],
  parts: [
    { id: "sponge", labelKey: "metaphor.sponge-buffer.sponge.thing", standsFor: "Buffer" },
    { id: "acid", labelKey: "metaphor.sponge-buffer.acid.thing", standsFor: "Acid" },
  ],
  mapping: [
    {
      thingKey: "metaphor.sponge-buffer.sponge.thing",
      conceptKey: "metaphor.sponge-buffer.sponge.concept",
      param: null,
    },
    { thingKey: "metaphor.sponge-buffer.acid.thing", conceptKey: "metaphor.sponge-buffer.acid.concept", param: null },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Buffering involves chemical equilibria.",
      cardKey: "metaphor.sponge-buffer.breaks.bound-1.card",
    },
    { id: "bound-2", text: "pH still changes slightly.", cardKey: "metaphor.sponge-buffer.breaks.bound-2.card" },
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
