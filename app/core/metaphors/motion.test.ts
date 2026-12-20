import { it, expect } from "vitest";
import { easeInOut, easeOut, spring, stagger, phase, speechClock, keyframes } from "./motion";
it("samples bounded monotone curves without history", () => {
  for (const curve of [easeInOut, easeOut, spring]) {
    expect(curve(0)).toBe(0);
    expect(curve(1)).toBe(1);
    for (let i = 100; i > 0; i--) expect(curve(i / 100)).toBeGreaterThanOrEqual(curve((i - 1) / 100));
  }
  expect(phase(0.5, 0.4, 0.6)).toBeCloseTo(0.5);
  expect(stagger(0, 3, 0.25)).toBeGreaterThan(stagger(2, 3, 0.25));
});
it("settles within short lines and dissolves for 200 ms", () => {
  expect(speechClock(0.05, 3).u).toBeCloseTo(0);
  expect(speechClock(0.9, 3).u).toBeCloseTo(1);
  expect(speechClock(1, 0.15).u).toBe(1);
  expect(keyframes(0.45, 2, [0, 0.5, 1]).mix).toBeCloseTo(0.5);
});
import balloons from "./specs/chemistry/balloons-vsepr";
import { initial } from "./spec";
import { molecularAngle } from "../illustrations/molecule";
it.each(["NH3", "H2O"])("compresses the tetrahedral angle after the pair begins to grow in %s", (variant) => {
  const state = initial(balloons, variant);
  const angle = (t: number) => {
    const f = balloons.simulate(state, "addLonePair", t).parts;
    return molecularAngle(f.balloon1.position!, f.balloon2.position!);
  };
  expect(angle(0)).toBeCloseTo(initial(balloons, "CH4").values.angle);
  expect(angle(1.5)).toBeLessThan(angle(0));
  expect(angle(1.5)).toBeGreaterThan(angle(3));
  expect(angle(3)).toBeCloseTo(state.values.angle);
  const f = balloons.simulate(state, "morphToMolecule", 1.5).parts;
  expect(f.balloon1.presence).toBeGreaterThan(0);
  expect(f["molecule.1"].presence).toBeGreaterThan(0);
  expect(f.balloon1.position).toEqual(f["molecule.1"].position);
});
import restaurant from "./specs/computing/restaurant-queue";
import switches from "./specs/computing/light-switches-logic";
it("replays one operation at a time without leaking the next command to other actions", () => {
  const state = { ...initial(restaurant), items: ["A", "B"], ops: ["dequeue", "enqueue C"] };
  const frame = (action: string, t: number) => restaurant.simulate(state, action, t).parts;
  expect(frame("arrive", 3)["queue.slot0"].presence).toBe(1);
  expect(frame("replayOps", 1.5)["queue.slot0"].label).toBe("B");
  expect(frame("replayOps", 3)["queue.slot1"].label).toBe("C");
  const stack = { ...state, variant: "lifo", ops: ["pop", "push C"] };
  expect(restaurant.simulate(stack, "replayOps", 3).parts["plateStack.1"].label).toBe("C");
});
it("waits 150 ms between switch contact and the light response", () => {
  const sample = (t: number) => switches.simulate(initial(switches), "toggle", t).parts;
  expect(sample(1.2)["switch.0"].rotation).toEqual(sample(3)["switch.0"].rotation);
  expect(sample(1.35).lamp.scale).toEqual(sample(0).lamp.scale);
  expect(sample(1.4).lamp.scale![0]).toBeGreaterThan(sample(0).lamp.scale![0]);
});
