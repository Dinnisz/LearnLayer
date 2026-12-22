import { ramp, pulse, mix } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { hashBuckets } from "../../../illustrations/animated/algorithms";
export default spec({
  id: "lockers-hash",
  version: 1,
  tier: "E",

  areas: ["other", "computing"],
  concepts: ["lockers-hash"],
  triggers: {
    pt: [
      "tabela de dispersão",
      "tabela hash",
      "colisão de chaves",
      "tabela de hash",
      "hash",
      "função de dispersão",
      "k mod",
    ],
    en: ["hash table", "hash collision", "hash function"],
  },
  antiTriggers: { pt: ["árvore"], en: ["tree"] },
  holds: ["Hash table buckets"],
  neverFor: ["tree"],
  parts: [
    { id: "key", standsFor: "Input" },
    { id: "lockers", standsFor: "Buckets" },
  ],
  mapping: [
    { part: "key", param: null },
    {
      part: "lockers",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Distinct keys may collide." },
    { id: "bound-2", text: "Order is lost." },
    { id: "bound-3", text: "A full table needs resizing." },
  ],
  variants: ["standard"],
  actions: [
    { id: "store", camera: { focus: "key", dolly: 0.085, orbit: 5 }, shows: "store", sets: ["key"], seconds: 3 },
  ],
  params: {
    key: param("count", "", "key", 10, 0, 1e30, false),
    bucket: param("dimensionless", "", "bucket", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({
    bucket: Number.isSafeInteger(v.key) ? hashBuckets([v.key], 6).findIndex((b) => b.length > 0) : NaN,
  }),
  ...compose((state, _a, u) => {
    const v = state.values,
      x = ((v.bucket % 3) - 1) * 1.01,
      y = Math.floor(v.bucket / 3) * 1.33 - 0.67,
      turn = 1.35 * pulse(u, 0.33, 1);
    return [
      p("lockers", "lockers", 0, 0, 0, 1.61),
      p(
        "key",
        "key",
        mix(-1.9, x, ramp(u, 0.15, 0.56)),
        y,
        2.1 - ramp(u, 0.37, 0.84) * 1.28,
        0.53,
        -0.42 + 0.5 * pulse(u, 0.57, 0.99),
      ),
      p(
        "lockers.cueDoor",
        "block",
        x - 0.38 * (1 - Math.cos(turn)),
        y,
        0.57 + 0.38 * Math.sin(turn),
        [0.62, 1, 0.04],
        [0, -turn, 0],
        ramp(u, 0.32, 0.5) * (1 - ramp(u, 0.91, 1)),
      ),
      p("key.cueHash", "arrow", x, y + 0.42, 1.3, 0.51, -Math.PI / 2, pulse(u, 0, 0.74), {
        focused: true,
        label: String(v.bucket),
      }),
    ];
  }),
});
