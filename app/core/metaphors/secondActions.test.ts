// The second actions show the step a scene's first action leaves out. Each test reads its expectation from the
// scene's own formula (derive), never from a number written here.
import { describe, it, expect } from "vitest";
import { MetaphorCatalog } from "./catalog";
import { initial } from "./spec";
import type { MetaphorSpec, MetaphorState } from "./types";

const scene = (id: string) => MetaphorCatalog.byId(id) as MetaphorSpec;
const at = (spec: MetaphorSpec, state: MetaphorState, action: string, u: number) =>
  spec.simulate(state, action, u * spec.actions.find((a) => a.id === action)!.seconds).parts;
const track = (spec: MetaphorSpec, state: MetaphorState, action: string, part: string, axis = 0, from = 0, to = 1) =>
  Array.from(
    { length: 401 },
    (_, i) => at(spec, state, action, from + ((to - from) * i) / 400)[part]!.position![axis]!,
  );
const turns = (xs: number[]) => xs.slice(1, -1).filter((x, i) => (x - xs[i]!) * (xs[i + 2]! - x) < 0).length;
const crests = (ys: number[]) => ys.slice(1, -1).filter((y, i) => y > ys[i]! && y > ys[i + 2]!).length;

describe("second actions", () => {
  it("are offered beside the first action and end on finite poses", () => {
    for (const [id, action] of [
      ["spring-mass", "heavier"],
      ["ball-on-string", "faster"],
      ["rope-wave", "higher"],
      ["dance-couples-equilibrium", "addReactant"],
      ["lock-key-enzyme", "inhibitor"],
      ["egg-carton-mole", "heavier"],
      ["two-balls-drop", "faster"],
    ]) {
      const spec = scene(id!);
      expect(spec.actions.map((a) => a.id)).toContain(action);
      expect(spec.actions[0]!.id).not.toBe(action);
      const end = at(spec, initial(spec, spec.variants[0]!), action!, 1);
      for (const f of Object.values(end)) expect(f.position!.every(Number.isFinite)).toBe(true);
    }
  });

  it("spring-mass: twice the mass swings with fewer turns, as T grows by √(2m/m)", () => {
    const spec = scene("spring-mass"),
      state = initial(spec, "standard"),
      v = state.values;
    const ratio = spec.derive({ ...v, m: 2 * v.m }).period! / spec.derive(v).period!;
    expect(ratio).toBeCloseTo(Math.SQRT2, 6);
    const release = turns(track(spec, state, "release", "mass")),
      heavier = turns(track(spec, state, "heavier", "mass", 0, 0.22, 1));
    expect(heavier).toBeLessThan(release);
    expect(heavier).toBeGreaterThanOrEqual(Math.floor(release / ratio) - 1);
    expect(at(spec, state, "heavier", 1)["mass.cueExtra"]!.presence).toBe(1);
  });

  it("ball-on-string: twice the speed makes the pull arrow as many times longer as m v² / r grows", () => {
    const spec = scene("ball-on-string"),
      state = initial(spec, "standard"),
      v = state.values;
    const ratio = spec.derive({ ...v, v: 2 * v.v }).force! / spec.derive(v).force!;
    const start = at(spec, state, "faster", 0.001)["cord.cuePull"]!.scale![0]!,
      end = at(spec, state, "faster", 1)["cord.cuePull"]!.scale![0]!;
    expect(end / start).toBeCloseTo(ratio, 1);
    expect(at(spec, state, "faster", 1).cord!.presence).toBe(1);
  });

  it("rope-wave: twice the frequency at the same speed packs λ / (v / 2f) times the crests", () => {
    const spec = scene("rope-wave"),
      state = initial(spec, "rope"),
      v = state.values;
    const ratio = v.wavelength! / (spec.derive(v).speed! / (2 * v.f!));
    const rope = (action: string) => {
      const end = at(spec, state, action, 1);
      return Object.keys(end)
        .filter((k) => k.startsWith("rope.") || k === "crest")
        .map((k) => end[k]!.position!)
        .sort((a, b) => a[0]! - b[0]!)
        .map((p) => p[1]!);
    };
    expect(crests(rope("higher")) / crests(rope("travel"))).toBeCloseTo(ratio, 0);
  });

  it("dance-couples: adding a reactant raises the product, and a new couple forms", () => {
    const spec = scene("dance-couples-equilibrium"),
      state = initial(spec, "standard"),
      v = state.values;
    expect(spec.derive({ ...v, A: v.A! + 1 }).product!).toBeGreaterThan(spec.derive(v).product!);
    const end = at(spec, state, "addReactant", 1);
    expect(end["solo.cueNew0"]!.position![2]!).toBeLessThan(0);
    expect(end["solo.cueNew1"]!.position![2]!).toBeGreaterThan(0);
  });

  it("lock-key: with the inhibitor in place the key stops short and no product leaves", () => {
    const spec = scene("lock-key-enzyme"),
      state = initial(spec, "fit");
    const fit = at(spec, state, "fit", 1),
      blocked = at(spec, state, "inhibitor", 1);
    expect(blocked.key!.position![0]!).toBeLessThan(fit.key!.position![0]! - 0.3);
    const site = blocked["lock.cueInhibitor"]!.position![0]! - fit.key!.position![0]!;
    expect(site).toBeGreaterThan(0);
    expect(site).toBeLessThan(0.5);
    expect(blocked["lock.cueProduct"]).toBeUndefined();
  });

  it("egg-carton: the same dozen with eggs of twice the molar mass doubles m and keeps n", () => {
    const spec = scene("egg-carton-mole"),
      state = initial(spec, "standard"),
      v = state.values;
    const heavy = spec.derive({ ...v, m: 2 * v.m!, M: 2 * v.M! });
    expect(heavy.n).toBeCloseTo(spec.derive(v).n!, 9);
    const mid = at(spec, state, "heavier", 0.8),
      eggs = Object.keys(mid).filter((k) => k.startsWith("eggs."));
    expect(eggs).toHaveLength(12);
    expect(mid.scale!.label).toBe(String(Math.round(2 * v.m!)) + " g");
    expect(mid["eggs.0"]!.scale![1]! / at(spec, state, "pack", 1)["eggs.0"]!.scale![1]!).toBeCloseTo(2 ** (1 / 3), 6);
  });

  it("two-balls: twice v0 lands at the same time, twice as far", () => {
    const spec = scene("two-balls-drop"),
      state = initial(spec, "standard"),
      v = state.values;
    const slow = spec.derive(v),
      fast = spec.derive({ ...v, v: 2 * v.v! });
    expect(fast.time).toBeCloseTo(slow.time!, 9);
    expect(fast.range! / slow.range!).toBeCloseTo(2, 9);
    const end = at(spec, state, "faster", 1),
      start = at(spec, state, "faster", 0).moving!.position![0]!;
    expect(end.moving!.position![1]).toBeCloseTo(end["moving.cueSlow"]!.position![1]!, 9);
    expect((end.moving!.position![0]! - start) / (end["moving.cueSlow"]!.position![0]! - start)).toBeCloseTo(
      fast.range! / slow.range!,
      6,
    );
  });
});
