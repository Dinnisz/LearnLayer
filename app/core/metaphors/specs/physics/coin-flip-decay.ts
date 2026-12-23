import { stagger, ramp, stepTime } from "../../motion";
// OpenStax UP3 §10
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "coin-flip-decay",
  version: 1,
  tier: "Q",

  areas: ["physics", "physicsChemistry", "biologyGeology", "geology"],
  concepts: ["coin-flip-decay"],
  triggers: {
    pt: [
      "decaimento radioativo",
      "meia vida",
      "semidesintegração",
      "semivida",
      "datação absoluta",
      "tempo de meia-vida",
      "período de semidesintegração",
      "isótopo",
      "radioativo",
      "radioativa",
    ],
    en: ["half life", "radioactive decay", "radiometric dating", "half-life", "isotope", "radioactive"],
  },
  antiTriggers: { pt: ["reações induzidas"], en: ["induced reactions"] },
  holds: ["Radioactive decay"],
  neverFor: ["induced reactions"],
  parts: [
    { id: "coins", standsFor: "Remaining nuclei" },
    { id: "tray", standsFor: "Half life" },
  ],
  mapping: [
    {
      part: "coins",
      param: "N",
    },
    {
      part: "tray",
      param: "T",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Individual decays are unpredictable.",
    },
    { id: "bound-2", text: "Decay occurs continuously." },
    { id: "bound-3", text: "Small samples fluctuate." },
  ],
  variants: ["standard"],
  actions: [
    { id: "toss", phases: [0, 0.3, 0.5, 0.83, 1], shows: "toss", sets: ["N0", "T", "t"], seconds: 3 },
    {
      id: "longer",
      phases: [0, 0.3, 0.5, 0.83, 1],
      shows: "twice the half-life: in the same time fewer coins leave the tray",
      sets: [],
      seconds: 3,
    },
  ],
  params: {
    N0: param("count", "", "N0", 20, 0, 1e30, false),
    T: param("time", "s", "T", 20, 1e-12, 1e30, false),
    t: param("time", "s", "t", 20, 0, 1e30, false),
    N: param("dimensionless", "", "N", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ N: v.N0 * 2 ** (-v.t / v.T) }),
  ...compose((state, action, u) => {
    // longer: the same time t with half-life 2T, so t / 2T periods pass.
    const v = state.values,
      periods = v.t / ((action === "longer" ? 2 : 1) * v.T),
      flips = Math.min(6, Math.max(1, Math.ceil(periods))),
      turn = (i: number) => stagger(i % 5, 5, u, 0.28) * flips,
      remaining = (i: number) => 20 * 2 ** ((-periods / flips) * stepTime(turn(i) / flips, flips) * flips);
    return [
      p("tray", "block", 0, -0.67, 0, [3.71, 0.12, 2.84], 0, 1, {
        label: u < 1 ? String(Math.round(v.N0 * 2 ** -Math.min(periods, Math.floor(u * flips)))) : undefined,
      }),
      ...seq(20, (i) =>
        p(
          "coins." + i,
          "disc",
          ((i % 5) - 2) * 0.89,
          -0.48 + Math.abs(Math.sin(pi * turn(i))) * (1 - u) + u * Math.sin(pi * u),
          Math.floor(i / 5) - 1.5,
          0.46,
          [(turn(i) - Math.floor(turn(i)) + (u === 1 ? 1 : 0)) * pi * 2, 0, 0],
          u === 1 ? Number((i * 7) % 20 < 20 * 2 ** -periods) : ramp(remaining(i) - ((i * 7) % 20), 0, 1),
        ),
      ),
    ];
  }),
});
