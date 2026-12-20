// Morin, Open Data Structures §1.2.1 / MIT 2.810 Little’s Law

import { spec, param } from "../../spec";
import { door, person, counter, plate } from "../../props";
import { scene, box, seq } from "../../sceneKit";
import type { MetaphorFrame } from "../../types";
export function replay(items: string[], ops: string[], stack = false) {
  const list = items.slice(),
    removed: string[] = [];
  if (items.length > 8 || ops.length > 12) return null;
  for (const op of ops) {
    const [cmd, value, ...extra] = op.trim().split(/\s+/);
    if (extra.length) return null;
    if (cmd === (stack ? "push" : "enqueue") && value?.length <= 12 && list.length < 8) list.push(value);
    else if (cmd === (stack ? "pop" : "dequeue") && !value && list.length)
      removed.push(stack ? list.pop()! : list.shift()!);
    else return null;
  }
  return { list, removed, next: stack ? list.at(-1) : list[0] };
}
export default spec({
  id: "restaurant-queue",
  version: 1,
  tier: "E",
  source: "Morin, Open Data Structures §1.2.1 / MIT 2.810 Little’s Law",
  titleKey: "metaphor.restaurant-queue.title",
  areas: ["other", "math", "computing"],
  concepts: ["fifo", "lifo", "bfs-queue", "arrival-service-rate", "utilization", "little-law"],
  triggers: {
    pt: ["fila", "pilha", "clientes", "taxa de chegada", "lei de Little", "FIFO", "LIFO"],
    en: ["queue", "stack", "push", "pop", "enqueue", "dequeue", "BFS", "Little’s law"],
  },
  antiTriggers: {
    pt: ["resistências", "circuito", "Ω", "prioridade", "árvore", "dispersão", "complexidade", "M/M/1"],
    en: ["priority", "heap", "tree", "hash", "complexity", "M/M/1"],
  },
  holds: ["FIFO, LIFO, BFS, deterministic service, Little’s law"],
  neverFor: ["priority queues, random waiting time predictions"],
  parts: [
    { id: "door", labelKey: "metaphor.restaurant-queue.door.thing", standsFor: "Insert" },
    { id: "queue", labelKey: "metaphor.restaurant-queue.queue.thing", standsFor: "FIFO queue" },
    { id: "counter", labelKey: "metaphor.restaurant-queue.counter.thing", standsFor: "Service" },
    { id: "waiter1", labelKey: "metaphor.restaurant-queue.waiter1.thing", standsFor: "Server" },
    { id: "waiter2", labelKey: "metaphor.restaurant-queue.waiter2.thing", standsFor: "Server" },
    { id: "waiter3", labelKey: "metaphor.restaurant-queue.waiter3.thing", standsFor: "Server" },
    { id: "plateStack", labelKey: "metaphor.restaurant-queue.plateStack.thing", standsFor: "LIFO stack" },
    { id: "kitchen", labelKey: "metaphor.restaurant-queue.kitchen.thing", standsFor: "Processing" },
  ],
  mapping: [
    {
      thingKey: "metaphor.restaurant-queue.door.thing",
      conceptKey: "metaphor.restaurant-queue.door.concept",
      param: "arrivalRate",
    },
    {
      thingKey: "metaphor.restaurant-queue.queue.thing",
      conceptKey: "metaphor.restaurant-queue.queue.concept",
      param: "items",
    },
    {
      thingKey: "metaphor.restaurant-queue.counter.thing",
      conceptKey: "metaphor.restaurant-queue.counter.concept",
      param: "serviceRate",
    },
    {
      thingKey: "metaphor.restaurant-queue.waiter1.thing",
      conceptKey: "metaphor.restaurant-queue.waiter1.concept",
      param: "servers",
    },
    {
      thingKey: "metaphor.restaurant-queue.plateStack.thing",
      conceptKey: "metaphor.restaurant-queue.plateStack.concept",
      param: "items",
    },
    {
      thingKey: "metaphor.restaurant-queue.kitchen.thing",
      conceptKey: "metaphor.restaurant-queue.kitchen.concept",
      param: "ops",
    },
  ],
  breaks: [
    {
      id: "random-arrivals",
      text: "Random arrivals can cause queues below capacity.",
      cardKey: "metaphor.restaurant-queue.breaks.random-arrivals.card",
    },
    {
      id: "people-cut-in",
      text: "Unlike people, FIFO items never jump the queue.",
      cardKey: "metaphor.restaurant-queue.breaks.people-cut-in.card",
    },
    {
      id: "fixed-capacity",
      text: "Fixed queues can reject new items.",
      cardKey: "metaphor.restaurant-queue.breaks.fixed-capacity.card",
    },
  ],
  variants: ["fifo", "lifo", "rates"],
  actions: [
    { id: "arrive", shows: "Enqueue", sets: [], seconds: 3 },
    { id: "serve", shows: "Dequeue", sets: [], seconds: 3 },
    { id: "pushPlate", shows: "Push", sets: [], seconds: 3 },
    { id: "popPlate", shows: "Pop", sets: [], seconds: 3 },
    { id: "replayOps", shows: "Replay operations", sets: [], seconds: 3 },
    { id: "rush", shows: "Increase arrivals", sets: ["arrivalRate"], seconds: 3 },
    { id: "addWaiter", shows: "Increase capacity", sets: ["servers"], seconds: 3 },
  ],
  params: {
    arrivalRate: param("rate", "1/min", "λ|lambda", 4, 0, 1e4),
    serviceRate: param("rate", "1/min", "μ|mu", 3, 0, 1e4),
    servers: param("count", "", "c", 1, 1, 3),
    items: param("count", "", "items", 4, 0, 8),
    ops: param("count", "", "ops", 0, 0, 12),
    wait: param("time", "min", "W", 2),
    load: param("dimensionless", "", "ρ", 1, 0, 1e12, true),
    size: param("count", "", "L", 1, 0, 1e12, true),
  },
  calculate: (v) => ({ load: v.arrivalRate / (v.servers * v.serviceRate), size: v.arrivalRate * v.wait }),
  build() {
    return scene(
      [
        box("kitchen", [0, -1.015, 0], [5.9, 0.025, 3.55], "floor"),

        ...door({ at: [-2.37, 0, -0.5], scale: 1.04 }),
        ...counter({ at: [1.65, -0.45, -0.58], scale: 1.12 }),
        ...seq(3, (i) =>
          person({ id: "waiter" + (i + 1), at: [1.03 + i * 0.62, -0.07, -1.3], scale: 1.24, pose: "point" }),
        ).flat(),
        ...seq(8, (i) =>
          person({
            id: "queue.slot" + i,
            at: [1.54 - 0.575 * i, -0.3, 0.81],
            scale: 0.94,
            pose: i % 3 === 2 ? "walk" : "stand",
            height: 1 + 0.04 * ((i % 5) - 2),
            width: 1 + 0.04 * ((i % 3) - 1),
          }).map((part) => ({ ...part, detail: i === 0 })),
        ).flat(),
        ...seq(8, (i) => plate({ id: "plateStack." + i, at: [2.15, 0.18 + i * 0.105, -0.43], scale: 0.53 })).flat(),
      ],
      -0.39,
      0.41,
    );
  },
  animate({ items, ops, values: v, variant }, action, u) {
    const parts: MetaphorFrame["parts"] = {};
    const stack = variant === "lifo",
      start = items ?? seq(Math.floor(v.items), () => ""),
      steps = ops ?? [];
    const result = action === "replayOps" ? replay(start, steps.slice(0, Math.floor(u * steps.length)), stack) : null;
    const list = result?.list ?? start;
    const rush =
      action === "rush" ? Math.floor(u * Math.min(4, Math.max(0, v.arrivalRate - v.servers * v.serviceRate) * 4)) : 0;
    const size = list.length + Number(action === "arrive") + rush;
    for (let i = 0; i < 8; i++) {
      const serve = action === "serve",
        shift = serve ? (i === 0 ? 1.38 : 0.575) * u : 0;
      const x = 1.54 - 0.575 * i + shift - (action === "arrive" && i === size - 1 ? 1.65 * (1 - u) : 0);
      parts["queue.slot" + i] = {
        position: [x, -0.3, 0.81],
        presence: Number(i < size && !(serve && !i && u === 1)),
        label: stack ? undefined : list[i],
      };
      const plates = (stack ? list.length : 3) + Number(action === "pushPlate");
      const lift = i === plates - 1 ? (action === "popPlate" ? u : action === "pushPlate" ? 1 - u : 0) : 0;
      parts["plateStack." + i] = {
        position: [2.15, 0.18 + i * 0.105 + lift, -0.43],
        presence: Number(i < plates && lift < 1),
        label: stack ? list[i] : undefined,
      };
    }
    for (let i = 0; i < 3; i++)
      parts["waiter" + (i + 1)] = { presence: Number(i < v.servers + Number(action === "addWaiter" && u > 0.45)) };
    return parts;
  },
});
