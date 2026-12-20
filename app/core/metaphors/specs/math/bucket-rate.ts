import { ramp, spring, pulse } from "../../motion";
// OpenStax Calculus 1 §5.3 / University Physics 2 §10.5

import { spec, param, clamp, type Values } from "../../spec";
import { evaluate, parseExpression } from "../../../math/expression";
import { bucket, tap, gauge, tank } from "../../props";
import { scene, tube, part, drum, box, blue, dim } from "../../sceneKit";
import type { MetaphorState, Point } from "../../types";
export function integrate(rate: (t: number, y: number) => number, y: number, end: number) {
  const h = end / 256;
  for (let i = 0; i < 256; i++) {
    const t = i * h,
      k = rate(t, y),
      l = rate(t + h / 2, y + (h * k) / 2),
      m = rate(t + h / 2, y + (h * l) / 2),
      n = rate(t + h, y + h * m);
    y += (h * (k + 2 * l + 2 * m + n)) / 6;
  }
  return y;
}
function calculate(v: Values, mode: string) {
  if (mode === "exponential") {
    const tau = v.narrowness * v.area || 1 / v.k;
    const level = v.sourceLevel + (v.level0 - v.sourceLevel) * Math.exp(-v.tEnd / tau);
    return { level, tau, rate: (v.sourceLevel - level) / tau, k: 1 / tau } as Values;
  }
  return { rate: v.inflow - v.outflow, level: v.level0 + v.tEnd * (v.inflow - v.outflow) };
}
export function volume({ values: v, expressions }: MetaphorState, time: number) {
  const rate = (name: string) => {
    const expr = expressions?.[name] && parseExpression(expressions[name]);
    return (t: number) => (expr ? evaluate(expr, { t }) : v[name]);
  };
  const a = rate("inflow"),
    b = rate("outflow");
  return integrate((t) => a(t) - b(t), v.level0, time);
}
export default spec({
  id: "bucket-rate",
  version: 1,
  tier: "Q",
  source: "OpenStax Calculus 1 §5.3 / University Physics 2 §10.5",
  titleKey: "metaphor.bucket-rate.title",
  areas: ["math", "physicsChemistry", "calculus", "economics", "biologyGeology"],
  concepts: [
    "stock-flow",
    "net-rate",
    "rate-of-change",
    "definite-integral-accumulation",
    "first-order-linear-ode",
    "rc-charging",
    "time-constant",
    "equilibrium",
  ],
  triggers: {
    pt: [
      "dívida pública",
      "défice orçamental",
      "nascimentos",
      "saldo natural",
      "caudal",
      "taxa de variação",
      "condensador",
      "constante de tempo",
      "RC",
      "acumulação",
      "arrefecimento",
    ],
    en: [
      "public debt",
      "budget deficit",
      "births",
      "flow rate",
      "rate of change",
      "capacitor",
      "time constant",
      "accumulation",
      "cooling",
    ],
  },
  antiTriggers: {
    pt: ["segunda ordem", "oscilação", "probabilidade", "crescimento ilimitado"],
    en: ["second order", "oscillation", "probability", "unbounded growth"],
  },
  holds: ["net rate, accumulation, linear relaxation and RC charging"],
  neverFor: ["oscillations, unlimited growth, probabilities"],
  parts: [
    { id: "tap", labelKey: "metaphor.bucket-rate.tap.thing", standsFor: "Inflow" },
    { id: "drain", labelKey: "metaphor.bucket-rate.drain.thing", standsFor: "Outflow" },
    { id: "bucket", labelKey: "metaphor.bucket-rate.bucket.thing", standsFor: "Accumulation" },
    { id: "reservoir", labelKey: "metaphor.bucket-rate.reservoir.thing", standsFor: "Source" },
    { id: "thinPipe", labelKey: "metaphor.bucket-rate.thinPipe.thing", standsFor: "Resistance" },
    { id: "levelMark", labelKey: "metaphor.bucket-rate.levelMark.thing", standsFor: "Change" },
    { id: "rateGauge", labelKey: "metaphor.bucket-rate.rateGauge.thing", standsFor: "Rate of change" },
  ],
  mapping: [
    { thingKey: "metaphor.bucket-rate.tap.thing", conceptKey: "metaphor.bucket-rate.tap.concept", param: "inflow" },
    {
      thingKey: "metaphor.bucket-rate.drain.thing",
      conceptKey: "metaphor.bucket-rate.drain.concept",
      param: "outflow",
    },
    {
      thingKey: "metaphor.bucket-rate.bucket.thing",
      conceptKey: "metaphor.bucket-rate.bucket.concept",
      param: "level",
    },
    {
      thingKey: "metaphor.bucket-rate.reservoir.thing",
      conceptKey: "metaphor.bucket-rate.reservoir.concept",
      param: "sourceLevel",
    },
    {
      thingKey: "metaphor.bucket-rate.thinPipe.thing",
      conceptKey: "metaphor.bucket-rate.thinPipe.concept",
      param: "narrowness",
    },
    {
      thingKey: "metaphor.bucket-rate.levelMark.thing",
      conceptKey: "metaphor.bucket-rate.levelMark.concept",
      param: "level",
    },
    {
      thingKey: "metaphor.bucket-rate.rateGauge.thing",
      conceptKey: "metaphor.bucket-rate.rateGauge.concept",
      param: "rate",
    },
  ],
  breaks: [
    {
      id: "no-negative-level",
      text: "Negative integrals measure signed change, not water below empty.",
      cardKey: "metaphor.bucket-rate.breaks.no-negative-level.card",
    },
    {
      id: "real-hole",
      text: "An ideal opening follows a square root law, unlike this linear tube.",
      cardKey: "metaphor.bucket-rate.breaks.real-hole.card",
    },
    {
      id: "capacitor-charge",
      text: "Opposite plate charges store energy in the electric field.",
      cardKey: "metaphor.bucket-rate.breaks.capacitor-charge.card",
    },
  ],
  variants: ["accumulate", "exponential", "stockFlow"],
  actions: [
    { id: "fill", shows: "Let time run", sets: ["tEnd"], seconds: 3 },
    { id: "pause", shows: "Read rate", sets: [], seconds: 3 },
    { id: "balance", shows: "Equalize rates", sets: ["outflow"], seconds: 3 },
    { id: "drainMore", shows: "Increase drainage", sets: ["outflow"], seconds: 3 },
    { id: "widenBase", shows: "Increase capacitance", sets: ["area"], seconds: 3 },
    { id: "markArea", phases: [0, 0.31, 0.53, 0.78, 1], shows: "Highlight accumulation", sets: [], seconds: 3 },
  ],
  params: {
    inflow: param("rate", "m³/s", "qin|entrada", 2),
    outflow: param("rate", "m³/s", "qout|saída", 0.5),
    level0: param("volume", "m³", "V0|y0", 0, -1e9),
    sourceLevel: param("voltage", "V", "ε|a|U", 12),
    narrowness: param("resistance", "Ω", "R", 1000, 1e-9),
    area: param("capacitance", "F", "C", 0.001, 1e-15),
    k: param("rate", "1/s", "k", 1, 1e-15),
    tEnd: param("time", "s", "t", 3),
    level: param("volume", "m³", "V|y", 0, -1e9, 1e12, true),
    tau: param("time", "s", "τ|tau", 1, 0, 1e12, true),
    rate: param("rate", "m³/s", "dV/dt", 1, -1e9, 1e12, true),
  },
  calculate,
  build({ variant }) {
    const exp = variant === "exponential";
    const pipe: Point[] = exp
      ? [
          [-1.42, -0.8, 0],
          [-0.62, -0.8, 0],
          [0.42, -0.8, 0],
        ]
      : [
          [0.58, 1.43, 0],
          [0.58, -1.25, 0],
        ];
    const reservoir = tank({ id: "reservoir", at: [-2, 0, 0], scale: 1.28 });
    reservoir[1].look = "accentFaint";
    return scene(
      [
        ...bucket({ at: [0.72, -0.38, 0], height: 2.26, radius: 1.04 }),
        drum("bucket.liquid", [0.72, -1.43, 0], 1.01, 1, "accentFaint"),
        box("levelMark", [1.77, -1.43, 0], [0.47, 0.05, 0.1], blue),
        ...(exp ? reservoir : tap({ at: [-0.02, 1.99, 0] })),
        tube(exp ? "thinPipe" : "tap.stream", pipe, exp ? 0.105 : 0.027, dim),
        part("bucket.drops", { kind: "particles", path: exp ? "thinPipe" : "tap.stream", count: 12 }, [0, 0, 0], blue),
        ...(exp
          ? []
          : [
              tube(
                "drain",
                [
                  [1.72, -1.25, 0],
                  [2.43, -1.25, 0],
                  [2.52, -1.68, 0],
                ],
                0.12,
              ),
            ]),
        ...Array.from({ length: 12 }, (_, i) =>
          box("levelMark.cue" + i, [-2.65 + 0.18 * i, -1.47, 0.5], [0.17, 1, 0.04], "accentFaint"),
        ),
        ...gauge({ id: "rateGauge", at: exp ? [-2, 1.52, 0] : [-1.42, 0.11, 0.44], scale: 0.82 }),
      ],
      -0.37,
      0.24,
    );
  },
  animate(state, action, u, linear) {
    const v = state.values,
      exp = state.variant === "exponential",
      t = action === "pause" || action === "balance" ? 1 : linear;
    const wide = action === "widenBase" ? 1 + 0.19 * u : 1;
    const at = (x: number) =>
      exp
        ? calculate({ ...v, area: v.area * wide ** 2, tEnd: x * v.tEnd }, state.variant).level
        : volume(state, x * v.tEnd);
    const level = at(t),
      low = Math.min(0, v.level0, at(1)),
      high = Math.max(1, exp ? v.sourceLevel : 0, v.level0, at(1));
    const h = 0.04 + 1.93 * clamp((level - low) / (high - low) - (action === "drainMore" ? u * 0.55 : 0));
    const area: import("../../types").MetaphorFrame["parts"] = {};
    if (action === "markArea" && u < 1)
      for (let i = 0; i < 12; i++) {
        const x = i / 12,
          rate = (at(x + 1 / 12) - at(x)) * 12;
        const height = rate / (1 + Math.abs(rate));
        area["levelMark.cue" + i] = {
          position: [-2.65 + 0.18 * i, -1.18 + height / 2, 0.5],
          level: Math.abs(height),
          presence: ramp(u, x * 0.85, (x + 1 / 12) * 0.85) * (1 - ramp(u, 0.91, 1)),
        };
      }
    return {
      ...area,
      "bucket.liquid": {
        angle: u === 1 ? undefined : 0.064 * pulse(u, 0, 0.6),
        level: h,
        position: [0.72, -1.5 + h / 2, 0],
        scale: [wide, 1, wide],
      },
      bucket: { scale: [wide, 1, wide] },
      levelMark: { position: [0.72 + wide * 1.05, -1.5 + h, 0] },
      "bucket.drops": { offset: t, presence: Number(action !== "pause" && action !== "markArea") },
      "rateGauge.needle": {
        angle: action === "balance" ? 0 : -spring(u) * Math.atan(exp ? (v.sourceLevel - level) / v.tau : v.rate),
      },
    };
  },
});
