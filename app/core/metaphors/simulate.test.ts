import { initial } from "./spec";
import { it, expect } from "vitest";
import circuit from "./specs/physics/water-circuit";
import { integrate, volume } from "./specs/math/bucket-rate";
import { replay } from "./specs/computing/restaurant-queue";
it("conserves junction current and loop voltage", () => {
  const v = { head: 12, r1: 6, r2: 3 };
  expect(circuit.derive(v, "parallel2")).toMatchObject({ flow: 6, flow1: 2, flow2: 4, req: 2, power2: 48 });
  const { flow, flow1, flow2, drop1, drop2 } = circuit.derive(v, "series2");
  expect(flow).toBe(flow1);
  expect(flow1).toBe(flow2);
  expect(drop1! + drop2!).toBeCloseTo(12);
});
it("integrates linear relaxation and polynomial input", () => {
  expect(integrate((_, y) => (12 - y) / 2, 0, 4)).toBeCloseTo(12 * (1 - Math.exp(-2)), 6);
  expect(
    volume(
      { values: { level0: 3, outflow: 1 }, expressions: { inflow: "t^2" }, variant: "accumulate", readouts: {} },
      3,
    ),
  ).toBeCloseTo(9);
});
it("preserves FIFO and LIFO and rejects underflow", () => {
  expect(replay(["a"], ["enqueue b", "dequeue"])).toEqual({ removed: ["a"], list: ["b"], next: "b" });
  expect(replay(["a"], ["push b", "pop"], true)).toEqual({ removed: ["b"], list: ["a"], next: "a" });
  expect(replay([], ["pop"], true)).toBeNull();
});

it("opens only the shared span and stops all branches without detaching the meter", () => {
  const state = initial(circuit, "parallel2");
  const frame = circuit.simulate(state, "cutPipe", 3);
  expect(frame.parts.pipe.visible).toBe(false);
  for (const id of ["pipe.upper", "pipe.lower", "flowMeter"]) expect(frame.parts[id].visible).not.toBe(false);
  for (const id of ["pipe.flow", "pipe.0.flow", "pipe.1.flow"]) expect(frame.parts[id].visible).toBe(false);
  const lower = circuit.build(state).parts.find((p) => p.id === "pipe.lower")!.primitive;
  expect(lower.kind === "tube" && lower.path.some((p) => p[1] === -1.34)).toBe(true);
});
