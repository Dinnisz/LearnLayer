// OpenStax UP3 §10
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "coin-flip-decay",
  version: 1,
  tier: "Q",
  source: "OpenStax UP3 §10",
  titleKey: "metaphor.coin-flip-decay.title",
  areas: ["physics", "physicsChemistry", "biologyGeology", "geology"],
  concepts: ["coin-flip-decay"],
  triggers: {
    pt: ["decaimento radioativo", "meia vida", "semivida", "datação absoluta"],
    en: ["half life", "radioactive decay", "radiometric dating"],
  },
  antiTriggers: { pt: ["reações induzidas"], en: ["induced reactions"] },
  holds: ["Radioactive decay"],
  neverFor: ["induced reactions"],
  parts: [
    { id: "coins", labelKey: "metaphor.coin-flip-decay.coins.thing", standsFor: "Remaining nuclei" },
    { id: "tray", labelKey: "metaphor.coin-flip-decay.tray.thing", standsFor: "Half life" },
  ],
  mapping: [
    {
      thingKey: "metaphor.coin-flip-decay.coins.thing",
      conceptKey: "metaphor.coin-flip-decay.coins.concept",
      param: "N",
    },
    {
      thingKey: "metaphor.coin-flip-decay.tray.thing",
      conceptKey: "metaphor.coin-flip-decay.tray.concept",
      param: "T",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Individual decays are unpredictable.",
      cardKey: "metaphor.coin-flip-decay.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Decay occurs continuously.", cardKey: "metaphor.coin-flip-decay.breaks.bound-2.card" },
    { id: "bound-3", text: "Small samples fluctuate.", cardKey: "metaphor.coin-flip-decay.breaks.bound-3.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "toss", shows: "toss", sets: ["N0", "T", "t"], seconds: 3 }],
  params: {
    N0: param("count", "", "N0", 20, 0, 1e30, false),
    T: param("time", "s", "T", 20, 1e-12, 1e30, false),
    t: param("time", "s", "t", 20, 0, 1e30, false),
    N: param("dimensionless", "", "N", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ N: v.N0 * 2 ** (-v.t / v.T) }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("tray", "block", 0, -0.67, 0, [3.71, 0.12, 2.84]),
      ...seq(20, (i) =>
        p(
          "coins." + i,
          "disc",
          ((i % 5) - 2) * 0.89,
          -0.48 + Math.sin(pi * u),
          Math.floor(i / 5) - 1.5,
          0.46,
          [u * pi * 2, 0, 0],
          (i * 7) % 20 < 20 * 2 ** ((-v.t * u) / v.T),
        ),
      ),
    ];
  }),
});
