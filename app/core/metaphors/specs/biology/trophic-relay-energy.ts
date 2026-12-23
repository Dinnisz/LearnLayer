import { phase, ramp, pulse } from "../../motion";
// OpenStax Biology 2e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "trophic-relay-energy",
  version: 1,
  tier: "Q",

  areas: ["biologyGeology", "biology"],
  concepts: ["trophic-relay-energy"],
  triggers: {
    pt: [
      "níveis tróficos",
      "energia trófica",
      "cadeia alimentar",
      "eficiência ecológica",
      "nível trófico",
      "consumidores secundários",
      "consumidores primários",
      "produtores",
      "teia alimentar",
      "ecossistema",
    ],
    en: ["trophic levels", "food chain", "ecological efficiency", "trophic level", "secondary consumers", "food web"],
  },
  antiTriggers: { pt: ["ciclos biogeoquímicos"], en: ["biogeochemical cycles"] },
  holds: ["Trophic energy transfer"],
  neverFor: ["biogeochemical cycles"],
  parts: [
    { id: "producer", standsFor: "Producer" },
    { id: "primary", standsFor: "Primary consumer" },
    { id: "secondary", standsFor: "Secondary consumer" },
  ],
  mapping: [
    {
      part: "producer",
      param: "energy",
    },
    {
      part: "primary",
      param: "first",
    },
    {
      part: "secondary",
      param: "second",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Ten percent is an average." },
    {
      id: "bound-2",
      text: "Matter cycles while energy dissipates.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "transfer", shows: "transfer", sets: ["energy", "efficiency"], seconds: 3 }],
  params: {
    energy: param("dimensionless", "kJ", "E", 10000, 0, 1e30, false),
    efficiency: param("dimensionless", "%", "η", 10, 0, 100, false),
    first: param("dimensionless", "kJ", "E1", 0, 0, 1e30, true),
    second: param("dimensionless", "kJ", "E2", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ first: (v.energy * v.efficiency) / 100, second: v.energy * (v.efficiency / 100) ** 2 }),
  ...compose(
    (state, _a, u) => {
      const v = state.values;
      return [
        ...["producer", "primary", "secondary"].flatMap((key, i) => [
          p(
            key + ".cueHeat",
            "wave",
            (i - 1) * 1.84,
            0.77 - i * 0.78 + phase(u, i * 0.37, i * 0.37 + 0.55),
            0.46,
            0.49,
            0,
            i < 2 ? (1 - v.efficiency / 100) * pulse(u, i * 0.37 + 0.04, i * 0.37 + 0.56) : 0,
            { look: "faint" },
          ),
          // The fraction that gets through, seen pouring in from the bucket before.
          ...(i === 0
            ? []
            : seq(4, (n) => {
                const from = i * 0.37 - 0.25 + n * 0.06,
                  w = phase(u, from, from + 0.2);
                return p(
                  key + ".cueDrop" + n,
                  "sphere",
                  (i - 2) * 1.84 + 0.62 + 1.2 * w,
                  1.45 - (i - 1) * 0.78 + 1.1 * w * (1 - w) - 1.75 * w * w,
                  0,
                  0.16,
                  0,
                  v.efficiency > 0 ? Number(w > 0 && w < 1) : 0,
                );
              })),
          p(key, "bucket", (i - 1) * 1.84, 0.77 - i * 0.78, 0, 0.91),
          p(
            key + ".level",
            "disc",
            (i - 1) * 1.84,
            // The energy fills the bucket from its bottom up.
            0.1 - i * 0.78 + 0.1 * (0.084 + 4.4 * (v.efficiency / 100) ** i),
            0,
            [0.79, 0.084 + 4.4 * (v.efficiency / 100) ** i, 0.79],
            0,
            i === 0 ? 1 : ramp(u, i * 0.37 - 0.13, i * 0.37 + 0.14),
            { look: "accentFaint" },
          ),
        ]),
      ];
    },
    () => ({ yaw: 0, pitch: 0.27 }),
  ),
});
