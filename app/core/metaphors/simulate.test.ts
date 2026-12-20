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

import { MetaphorCatalog } from "./catalog";
import { binomial } from "./specs/math/galton-board";
import { apply } from "./specs/math/function-machine";
it("checks roots, compositions, signed projections, powers and normalized mass", () => {
  const derive = (id: string, v: Record<string, number>) => MetaphorCatalog.byId(id)!.derive(v);
  expect(derive("balance-scale", { a: 2, b: 1, c: 1, d: 3 })).toMatchObject({ x: 2, left: 5, right: 5 });
  expect(derive("balance-scale", { a: 1, b: 1, c: 1, d: 3 }).x).toBeUndefined();
  expect(apply("2*x+1", "x^2", 3)).toBe(19);
  expect(derive("sun-shadow-projection", { length: 3, angle: 120, b: 2 }).dot).toBeCloseTo(-3);
  expect(derive("turntable-zoom-complex", { r: 2, theta: Math.PI / 2, n: 3 }).radius).toBe(8);
  expect(Array.from({ length: 11 }, (_, k) => binomial(10, k, 0.4)).reduce((x, y) => x + y)).toBeCloseTo(1);
});
it("checks integral approximations, orientation and constrained extrema", () => {
  const slices = MetaphorCatalog.byId("bread-slices-volume")!.derive({ a: 0, b: 1, n: 100 });
  expect(slices.sum).toBeCloseTo(slices.volume!, 3);
  expect(MetaphorCatalog.byId("rubber-grid")!.derive({ a: -2, b: 1, c: 0, d: 3 }).J).toBeCloseTo(-6);
  expect(MetaphorCatalog.byId("trail-on-hill")!.derive({ c: 1, x: 1, y: 0 }).residual).toBe(0);
});

import { invariantFailure } from "./invariants";
it("rejects mismatched solutions and undefined slopes", () => {
  const slope = MetaphorCatalog.byId("stairs-slope")!;
  expect(invariantFailure(slope, { dy: 1, dx: 2 }, "standard", "m=0,5")).toBeNull();
  expect(invariantFailure(slope, { dy: 1, dx: 2 }, "standard", "m=2")).toBeTruthy();
  expect(invariantFailure(slope, { dy: 1, dx: 0 }, "standard", "")).toBeTruthy();
});

import { structure } from "./structural";
import { assignments } from "./specs/computing/labeled-boxes-variables";
it("checks actual binary search input and rejects unordered lists", () => {
  const spec = MetaphorCatalog.byId("phone-book-binary")!,
    state = initial(spec);
  const entries = ["2", "4", "7", "9", "7"].map((symbol, i) => ({
    symbol,
    value: null,
    unit: null,
    param: i === 4 ? "target" : "items",
  }));
  expect(structure(spec, state, entries, "2 4 7 9", "index 2")).toBe(true);
  expect(state.values.index).toBe(2);
  expect(structure(spec, state, entries.reverse(), "", "2")).toBe(false);
  expect(assignments(["x=2", "y=x", "x=5"])).toEqual(["x = 5", "y = 2"]);
});
it("simulates discrete steps and checks economic equilibrium", () => {
  const get = (id: string) => MetaphorCatalog.byId(id)!;
  expect(get("russian-dolls-recursion").derive({ n: 4 })).toMatchObject({ result: 24 });
  expect(get("road-map-graph").derive({ cost: 2 })).toMatchObject({ distance: 3 });
  expect(get("nested-boxes-classes").derive({ figure: 1 })).toMatchObject({ valid: 1 });
  expect(get("market-stalls").derive({ a: 80, b: 2, c: 20, d: 1 })).toEqual({ price: 20, quantity: 40 });
  expect(get("restaurant-queue").check({ size: 9, arrivalRate: 3, wait: 3 }, "rates")?.ok).toBe(true);
  expect(get("restaurant-queue").check({ size: 5, arrivalRate: 3, wait: 3 }, "rates")?.ok).toBe(false);
});

import { classroom } from "./classroom";
it("checks classroom outcomes before showing symbolic cards and layers", () => {
  const cards = MetaphorCatalog.byId("card-decks-meiosis")!,
    state = initial(cards);
  expect(classroom(cards.id, state, ["Aa", "Aa"], "Aa × Aa", "AA Aa aa")).toBe(true);
  expect(state.ops).toEqual(["AA", "Aa", "Aa", "aa"]);
  expect(classroom(cards.id, state, ["Aa", "Aa"], "Aa × Aa", "AA only")).toBe(false);
  expect(classroom("newspaper-pile-strata", state, ["A", "B", "C"], "A B C", "C B A")).toBe(false);
});
