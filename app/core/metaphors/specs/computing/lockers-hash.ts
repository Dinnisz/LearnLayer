// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { hashBuckets } from "../../../illustrations/animated/algorithms";
export default spec({
  id: "lockers-hash",
  version: 1,
  tier: "E",
  source: "Morin, Open Data Structures / OpenStax Introduction to Computer Science",
  titleKey: "metaphor.lockers-hash.title",
  areas: ["other", "computing"],
  concepts: ["lockers-hash"],
  triggers: { pt: ["tabela de dispersão", "tabela hash", "colisão de chaves"], en: ["hash table", "hash collision"] },
  antiTriggers: { pt: ["árvore"], en: ["tree"] },
  holds: ["Hash table buckets"],
  neverFor: ["tree"],
  parts: [
    { id: "key", labelKey: "metaphor.lockers-hash.key.thing", standsFor: "Input" },
    { id: "lockers", labelKey: "metaphor.lockers-hash.lockers.thing", standsFor: "Buckets" },
  ],
  mapping: [
    { thingKey: "metaphor.lockers-hash.key.thing", conceptKey: "metaphor.lockers-hash.key.concept", param: null },
    {
      thingKey: "metaphor.lockers-hash.lockers.thing",
      conceptKey: "metaphor.lockers-hash.lockers.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Distinct keys may collide.", cardKey: "metaphor.lockers-hash.breaks.bound-1.card" },
    { id: "bound-2", text: "Order is lost.", cardKey: "metaphor.lockers-hash.breaks.bound-2.card" },
    { id: "bound-3", text: "A full table needs resizing.", cardKey: "metaphor.lockers-hash.breaks.bound-3.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "store", shows: "store", sets: ["key"], seconds: 3 }],
  params: {
    key: param("count", "", "key", 10, 0, 1e30, false),
    bucket: param("dimensionless", "", "bucket", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ bucket: hashBuckets([v.key], 6).findIndex((b) => b.length > 0) }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("lockers", "lockers", 0, 0, 0, 1.61),
      p("key", "key", ((v.bucket % 3) - 1) * 1.01, Math.floor(v.bucket / 3) * 1.33 - 0.67, 2.1 - u * 1.28, 0.53, -0.42),
    ];
  }),
});
