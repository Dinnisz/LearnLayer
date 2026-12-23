import { phase, ramp, spring } from "../../motion";
// OpenStax University Physics 2, §§9.1–9.5, 10.2–10.3

import { spec, param, clamp, type Values } from "../../spec";
import { scene, seq, part, tube, blue, dim, drum, pi, ball, box } from "../../sceneKit";
import { pump, gauge } from "../../props";
import type { Point, ScenePart, MetaphorFrame } from "../../types";
import { CircuitSolver, type CircuitSpec } from "../../../illustrations/circuit";
export function equivalent(circuit: CircuitSpec, a: string, b: string) {
  return CircuitSolver.equivalentResistance(circuit, a, b);
}
const count = (v: string) => Number(v.at(-1)) || 1;
const params = {
  head: param("voltage", "V", "V|U|ε|ΔV|tensão|voltage", 12, 0, 1000),
  flow: param("current", "A", "I|corrente|current", 2, 0, 1e9, true),
  req: param("resistance", "Ω", "Req|R_eq", 6, 0, 1e9, true),
  ...Object.fromEntries(
    [1, 2, 3].flatMap((i) => [
      ["r" + i, param("resistance", "Ω", "R" + i + (i === 1 ? "|R" : ""), [6, 3, 9][i - 1], 0.001, 1e7)],
      ["flow" + i, param("current", "A", "I" + i, 1, 0, 1e9, true)],
      ["drop" + i, param("voltage", "V", "V" + i + "|U" + i, 1, 0, 1000, true)],
      ["power" + i, param("power", "W", "P" + i, 1, 0, 1e12, true)],
    ]),
  ),
};
function calculate(v: Values, variant: string) {
  const rs = seq(count(variant), (i) => v["r" + (i + 1)]);
  const parallel = variant.startsWith("parallel");
  const sum = rs.reduce((s, r) => s + (parallel ? 1 / r : r), 0);
  const req = parallel ? 1 / sum : sum,
    flow = v.head / req;
  const out: Values = { flow, req };
  rs.forEach((r, i) => {
    const f = parallel ? v.head / r : flow,
      d = parallel ? v.head : r * f;
    out["flow" + (i + 1)] = f;
    out["drop" + (i + 1)] = d;
    out["power" + (i + 1)] = f * d;
  });
  return out;
}
export default spec({
  id: "water-circuit",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: [
    "ohm-law",
    "series",
    "parallel",
    "kirchhoff-node",
    "kirchhoff-loop",
    "equivalent-resistance",
    "power-dissipation",
  ],
  triggers: {
    pt: [
      "resistência",
      "resistências",
      "corrente",
      "Ω",
      "lei de Ohm",
      "em paralelo",
      "circuito elétrico",
      "Kirchhoff",
      "bateria",
      "intensidade da corrente",
      "em série",
      "associação de resistências",
      "pilha",
    ],
    en: [
      "resistor",
      "resistance",
      "current",
      "Ohm",
      "parallel circuit",
      "Kirchhoff",
      "resistors",
      "battery",
      "electric current",
      "in series",
      "in parallel",
    ],
  },
  antiTriggers: {
    pt: ["corrente alternada", "condensador", "indução", "díodo", "semicondutor", "campo elétrico"],
    en: ["alternating current", "capacitor", "induction", "diode", "semiconductor", "electric field"],
  },
  holds: ["steady DC, series and parallel resistors, Kirchhoff and power"],
  neverFor: ["AC, charging capacitors, induction, semiconductors"],
  parts: [
    { id: "pump", standsFor: "Battery" },
    { id: "pipe", standsFor: "Wire" },
    { id: "narrow1", standsFor: "Resistor" },
    { id: "narrow2", standsFor: "Resistor" },
    { id: "narrow3", standsFor: "Resistor" },
    { id: "junction", standsFor: "Node" },
    { id: "flowMeter", standsFor: "Current" },
    { id: "pressureGauge", standsFor: "Voltage" },
  ],
  mapping: [
    { part: "pump", param: "head" },
    { part: "pipe", param: null },
    {
      part: "narrow1",
      param: "r1",
    },
    {
      part: "narrow2",
      param: "r2",
    },
    {
      part: "narrow3",
      param: "r3",
    },
    {
      part: "junction",
      param: null,
    },
    {
      part: "flowMeter",
      param: "flow",
    },
    {
      part: "pressureGauge",
      param: "drop1",
    },
  ],
  breaks: [
    {
      id: "cut-wire",
      text: "A cut pipe leaks. Breaking the shared return path stops current in every branch.",
      visual: "cutPipe",
    },
    {
      id: "drift-speed",
      text: "Signals travel much faster than electrons drift.",
    },
    {
      id: "no-ac-or-capacitor",
      text: "This model covers only steady resistive DC.",
    },
    {
      id: "electron-direction",
      text: "Electron drift in metal opposes conventional current.",
    },
  ],
  variants: ["single", "series2", "series3", "parallel2", "parallel3"],
  actions: [
    { id: "open", shows: "Start the pump", sets: [], seconds: 3 },
    { id: "narrow", shows: "Raise resistance", sets: ["r1", "r2", "r3"], seconds: 3 },
    { id: "addParallel", phases: [0, 0.25, 0.4, 0.65, 1], shows: "Connect a branch", sets: [], seconds: 3 },
    { id: "measureFlow", shows: "Read series meter", sets: [], seconds: 3 },
    { id: "measurePressure", shows: "Compare two points", sets: [], seconds: 3 },
    { id: "cutPipe", phases: [0, 0.36, 0.47, 0.59, 1], shows: "Break the loop", sets: [], seconds: 3 },
    {
      id: "toCircuit",
      phases: [0, 0.15, 0.75, 1],
      shows:
        "the real circuit in the same places: a cell for the pump, resistors for the narrowings, wires for the pipes",
      sets: [],
      seconds: 3,
      bridge: true,
    },
  ],
  params,
  calculate,
  build({ variant, values: v }) {
    const n = count(variant),
      parallel = variant.startsWith("parallel");
    const parts: ScenePart[] = [
      ...pump({ at: [-2.37, 0, 0], scale: 0.68 }),
      ...gauge({ id: "flowMeter", at: [0.42, -1.34, 0.1], scale: 0.54 }),
    ];
    function path(id: string, points: Point[], count: number) {
      parts.push(
        tube(id, points, 0.149, dim),
        part(id + ".flow", { kind: "particles", path: id, count }, [0, 0, 0], blue),
      );
    }
    path(
      "pipe",
      [
        [1.72, 0.38, 0],
        [2.28, 0.38, 0],
        [2.38, 0.2, 0],
        [2.38, -1.15, 0],
        [2.2, -1.34, 0],
        [-2.2, -1.34, 0],
        [-2.37, -1.18, 0],
        [-2.37, 0.22, 0],
        [-2.21, 0.38, 0],
        [-1.72, 0.38, 0],
      ],
      38,
    );
    // Interrupt only a short span, leaving the meter on the return line.
    const pipe = parts.find((p) => p.id === "pipe")!;
    pipe.anchor = [2.38, -0.47, 0];
    if (pipe.primitive.kind === "tube") {
      const route = pipe.primitive.path;
      parts.push(
        tube("pipe.upper", [...route.slice(0, 3), [2.38, -0.13, 0]], 0.149, dim),
        tube("pipe.lower", [[2.38, -0.81, 0], ...route.slice(3)], 0.149, dim),
      );
    }
    if (parallel)
      for (const x of [-1.72, 1.72]) {
        const id = x < 0 ? "junction" : "junction.right";
        parts.push(
          ball(id, [x, 0.38, 0], 0.193, "solid"),
          drum(id + ".union", [x + Math.sign(x) * 0.21, 0.38, 0], 0.207, 0.14, "solid", [0, 0, pi / 2]),
        );
      }
    for (let i = 0; i < n; i++) {
      const x = parallel ? 0 : (i - (n - 1) / 2) * 1.13,
        y = parallel ? 0.38 + ((n - 1) / 2 - i) * 0.8 : 0.38;
      const r = 0.145 - 0.096 * clamp((Math.log10(v["r" + (i + 1)]) + 0.25) / 1.4);
      if (parallel || i === 0)
        path(
          "pipe." + i,
          [
            [-1.72, 0.38, 0],
            [-1.48, y, 0],
            [-1.16, y, 0],
            [1.16, y, 0],
            [1.48, y, 0],
            [1.72, 0.38, 0],
          ],
          17,
        );
      parts.push(drum("narrow" + (i + 1), [x, y, 0], r, 0.72, "structure", [0, 0, pi / 2]));
      for (const side of [-1, 1])
        parts.push(
          drum(
            "narrow" + (i + 1) + "." + side,
            [x + side * 0.4, y, 0],
            0.16,
            0.13,
            "structure",
            [0, 0, (-side * pi) / 2],
            r,
          ),
        );
      if (!i) {
        parts.push(...gauge({ id: "pressureGauge", at: [x, y + 0.72, 0], scale: 0.44 }));
        for (const side of [-1, 1])
          parts.push(
            tube(
              "pressureGauge.tap" + side,
              [
                [x + side * 0.49, y, 0],
                [x + side * 0.47, y + 0.54, 0],
                [x, y + 0.72, 0],
              ],
              0.035,
            ),
          );
      }
    }
    // toCircuit: the same loop as a circuit diagram. Thin wires follow the pipes (with a gap at the cell), an IEC
    // resistor (a box) sits on each narrowing, and the cell's long and short plates take the pump's place.
    const route = (parts.find((p) => p.id === "pipe")!.primitive as { path: Point[] }).path;
    parts.push(
      tube("pipe.cueWire", [...route.slice(0, 7), [-2.37, -0.1, 0]], 0.035, "solid"),
      tube("pipe.cueWire2", [[-2.37, 0.1, 0], ...route.slice(7)], 0.035, "solid"),
      box("pump.cueCell", [-2.37, 0.1, 0], [0.62, 0.04, 0.16], "solid"),
      box("pump.cueCellShort", [-2.37, -0.1, 0], [0.32, 0.1, 0.16], "solid"),
    );
    for (const p of [...parts])
      if (/^pipe\.\d+$/.test(p.id) && p.primitive.kind === "tube")
        parts.push(tube(p.id + ".cueWire", p.primitive.path, 0.035, "solid"));
    for (let i = 1; i <= n; i++) {
      const d = parts.find((p) => p.id === "narrow" + i)!;
      parts.push(box("narrow" + i + ".cueResistor", d.position, [0.72, 0.26, 0.1], "solid"));
    }
    return scene(parts, -0.27, 0.22);
  },
  animate({ values: v, variant }, requested, at) {
    // toCircuit starts from the running loop (open, settled) and trades each piece for its circuit symbol.
    const bridge = requested === "toCircuit",
      action = bridge ? "open" : requested,
      u = bridge ? 1 : at;
    const parts: MetaphorFrame["parts"] = {};
    const cut = action === "cutPipe" ? ramp(u, 0.32, 0.45) : 0;
    const t =
      action === "cutPipe"
        ? Math.min(0.38, u)
        : action === "open"
          ? u * u
          : action === "narrow"
            ? u * (1.55 - 0.55 * u)
            : u;
    const meter = spring(phase(u, 0.06, 1));
    const flow = v.flow / (1 + v.flow);
    parts["pipe.flow"] = { offset: t * flow, presence: 1 - cut };

    parts.pipe = { presence: 1 - cut };
    parts["pipe.upper"] = parts["pipe.lower"] = { presence: cut };

    for (let i = 0; i < count(variant); i++) {
      const visible = action !== "addParallel" || i === 0 ? 1 : ramp(u, 0.19, 0.4);
      parts["pipe." + i] = { presence: visible };
      parts["pipe." + i + ".flow"] = {
        offset: (t * v["flow" + (i + 1)]) / (1 + v.flow),
        presence: visible * (1 - (action === "cutPipe" ? ramp(u, 0.4 + i * 0.06, 0.56 + i * 0.06) : 0)),
      };
      parts["narrow" + (i + 1)] = {
        presence: visible,
        scale: [
          action === "narrow" ? 1.5 - 0.5 * ramp(u, 0, 0.48) : 1,
          1,
          action === "narrow" ? 1.5 - 0.5 * ramp(u, 0, 0.48) : 1,
        ],
      };
    }
    for (let i = 2; i <= 5; i++) parts["pump." + i] = { angle: t * flow * 2 * pi };
    parts["flowMeter.needle"] = { angle: cut === 1 ? 0 : -flow * meter * (1 - cut) };
    parts["pressureGauge.needle"] = { angle: (-meter * v.drop1) / (1 + v.drop1) };
    for (const k of ["flowMeter", "pressureGauge"])
      parts[k] = {
        scale: [1, 1, 1].map(
          () => 1 + (action === (k === "flowMeter" ? "measureFlow" : "measurePressure") ? 0.4 * meter : 0),
        ) as Point,
      };
    if (bridge) {
      const morph = ramp(at, 0.15, 0.75);
      for (const [id, f] of Object.entries(parts))
        if (/^(pipe|narrow|junction)/.test(id)) parts[id] = { ...f, presence: (f.presence ?? 1) * (1 - morph) };
      for (const id of ["pump", "pump.1", "pump.2", "pump.3", "pump.4", "pump.5", "junction", "junction.right"])
        parts[id] = { ...parts[id], presence: 1 - morph };
      for (const id of ["pipe.cueWire", "pipe.cueWire2", "pump.cueCell", "pump.cueCellShort"])
        parts[id] = { presence: morph };
      for (let i = 0; i < count(variant); i++) {
        parts["pipe." + i + ".cueWire"] = { presence: morph };
        parts["narrow" + (i + 1) + ".cueResistor"] = { presence: morph };
      }
    }
    return parts;
  },
});
