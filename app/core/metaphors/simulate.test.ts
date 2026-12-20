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

import landscape, { criticalPoint } from "./specs/physics/ball-landscape";
import wheel from "./specs/calculus/paddle-wheel";
import rain from "./specs/calculus/rain-net";
import balloons from "./specs/chemistry/balloons-vsepr";
import hydrogen from "./specs/physics/energy-stairs";
import equilibrium from "./specs/chemistry/dance-couples-equilibrium";
it("conserves sliding energy and classifies a saddle", () => {
  for (let h = 0; h <= 10; h++) {
    const r = landscape.derive({ mass: 3, g: 9.81, h0: 10, h });
    expect(r.kinetic! + r.potential!).toBeCloseTo(294.3);
    expect(1.5 * r.speed! ** 2).toBeCloseTo(r.kinetic!);
  }
  expect(criticalPoint("x^2-y^2", 0, 0)?.classification).toBe("saddle");
});
it("measures angular speed as half the normal curl", () => {
  const r = wheel.derive({ x: 0, y: 0, z: 0 });
  expect(r.curl).toBeCloseTo(2);
  expect(r.omega).toBeCloseTo(1);
  expect(wheel.derive({ x: 1, y: 2, z: 3 }, "expansion").omega).toBeCloseTo(0);
});
it("orients the surface and cancels uniform flux on a closed box", () => {
  const v = { field: 5, area: 2, angle: 60, charge: 0 };
  expect(rain.derive(v).flux).toBeCloseTo(5);
  expect(rain.derive(v, "flip").flux).toBeCloseTo(-5);
  expect(rain.derive(v, "closed").flux).toBeCloseTo(0);
});
it("uses the molecule catalogue and Balmer energy gap", () => {
  for (const [name, angle] of Object.entries({ H2O: 104.5, NH3: 107, CH4: 109.47, CO2: 180, BF3: 120 }))
    expect(balloons.derive({}, name).angle).toBeCloseTo(angle, 2);
  expect(hydrogen.derive({ from: 3, to: 2 }).wavelength).toBeCloseTo(656, 0);
});
it("checks the equilibrium quotient", () => {
  const x = equilibrium.derive({ A: 1, B: 1, K: 4 }).product!;
  expect(x / (1 - x) ** 2).toBeCloseTo(4);
});
