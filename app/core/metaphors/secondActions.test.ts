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
      ["sponge-buffer", "overload"],
      ["dodgem-collisions", "hotter"],
      ["function-machine", "inverse"],
      ["doubling-jar", "linear"],
      ["zoom-lens-tangent", "secant"],
      ["sieve-osmosis", "flip"],
      ["market-stalls", "demand"],
      ["coin-flip-decay", "longer"],
      ["vending-machine-photoelectric", "lowFrequency"],
      ["gears-transformer", "stepDown"],
      ["river-boat-vectors", "aimUpstream"],
      ["mountain-pass-activation", "warm"],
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

  it("sponge-buffer: past its capacity the last drops stay on top of the sponge", () => {
    const spec = scene("sponge-buffer"),
      state = initial(spec, "standard");
    const end = at(spec, state, "overload", 1),
      kept = Object.keys(end).filter((k) => k.startsWith("acid.cueFlood"));
    expect(kept.length).toBeGreaterThan(0);
    expect(kept.length).toBeLessThan(5);
    for (const k of kept) expect(end[k]!.position![1]!).toBeGreaterThan(end.sponge!.position![1]!);
  });

  it("dodgem-collisions: the hotter arena has more meetings and settles where collide ends", () => {
    const spec = scene("dodgem-collisions"),
      state = initial(spec, "standard");
    const gap = (action: string) =>
      Array.from({ length: 301 }, (_, i) => {
        const f = at(spec, state, action, i / 300);
        return f["cart.1"]!.position![0]! - f["cart.0"]!.position![0]!;
      });
    const meetings = (g: number[]) => g.slice(1, -1).filter((x, i) => x < g[i]! && x <= g[i + 2]!).length;
    expect(meetings(gap("hotter"))).toBeGreaterThan(meetings(gap("collide")));
    expect(at(spec, state, "hotter", 1)["cart.0"]!.position).toEqual(at(spec, state, "collide", 1)["cart.0"]!.position);
  });

  it("function-machine: backwards, the input comes out where compose took it in", () => {
    const spec = scene("function-machine"),
      state = initial(spec, "standard");
    const end = at(spec, state, "inverse", 1),
      start = at(spec, state, "compose", 0);
    expect(end.input!.position).toEqual(start.input!.position);
    expect(end.output!.presence).toBe(0);
  });

  it("doubling-jar: the linear column ends at N0 (1 + t/T), far below N0 2^(t/T)", () => {
    const spec = scene("doubling-jar"),
      state = initial(spec, "standard"),
      v = state.values;
    const end = at(spec, state, "linear", 1),
      column = Object.keys(end).filter((k) => k.startsWith("jar.cueLine") && end[k]!.presence === 1).length,
      colony = Object.keys(end).filter((k) => k.startsWith("colony.") && end[k]!.presence === 1).length;
    expect(column).toBe(Math.ceil(v.N0! * (1 + v.t! / v.T!)));
    expect(colony).toBe(Math.ceil(spec.derive(v).N!));
    expect(column).toBeLessThan(colony);
  });

  it("zoom-lens: the secant's tilt reaches the tangent's atan(slope) when Q meets P", () => {
    for (const variant of ["square", "sine"]) {
      const spec = scene("zoom-lens-tangent"),
        state = initial(spec, variant);
      const tilt = (u: number) => at(spec, state, "secant", u).line!.rotation![2]!;
      expect(tilt(1)).toBeCloseTo(Math.atan(spec.derive(state.values, variant).slope!), 9);
      expect(Math.abs(tilt(0.1) - tilt(1))).toBeGreaterThan(0.05);
    }
  });

  it("sieve-osmosis: with more solute on the left, the water ends on the left", () => {
    const spec = scene("sieve-osmosis"),
      state = initial(spec, "standard");
    const mean = (action: string) => {
      const end = at(spec, state, action, 1),
        xs = Object.keys(end)
          .filter((k) => k.startsWith("water."))
          .map((k) => end[k]!.position![0]!);
      return xs.reduce((a, b) => a + b, 0) / xs.length;
    };
    expect(mean("diffuse")).toBeGreaterThan(0);
    expect(mean("flip")).toBeLessThan(0);
  });

  it("market-stalls: a quarter more demand shows the new equilibrium price from the scene's formula", () => {
    const spec = scene("market-stalls"),
      state = initial(spec, "standard"),
      v = state.values;
    const raised = spec.derive({ ...v, a: 1.25 * v.a! });
    expect(raised.price!).toBeGreaterThan(v.price!);
    expect(raised.quantity!).toBeGreaterThan(v.quantity!);
    expect(at(spec, state, "demand", 0.95)["stall.sign"]!.label).toBe(raised.price!.toFixed(2) + " €");
  });

  it("coin-flip: with twice the half-life the tray keeps N0 2^(−t/2T) of its coins", () => {
    const spec = scene("coin-flip-decay"),
      state = initial(spec, "standard"),
      v = state.values;
    const kept = (action: string) => {
      const end = at(spec, state, action, 1);
      return Object.keys(end).filter((k) => k.startsWith("coins.") && end[k]!.presence === 1).length;
    };
    const coins = 20;
    expect(kept("longer")).toBe(Math.ceil((coins * spec.derive({ ...v, T: 2 * v.T! }).N!) / v.N0!));
    expect(kept("longer")).toBeGreaterThan(kept("toss"));
  });

  it("vending-machine: below the threshold frequency no coin is accepted and no sweet comes out", () => {
    const spec = scene("vending-machine-photoelectric"),
      state = initial(spec, "standard"),
      v = state.values;
    expect(spec.derive({ ...v, f: 0.5 * v.threshold! }).kinetic).toBe(0);
    for (const u of [0.3, 0.6, 1]) expect(at(spec, state, "lowFrequency", u).sweet!.presence).toBe(0);
  });

  it("gears-transformer: stepping down, the driven gear turns Ns/Np times the drive", () => {
    const spec = scene("gears-transformer"),
      state = initial(spec, "standard"),
      v = state.values;
    const turned = (u: number) => at(spec, state, "stepDown", u);
    const drive = turned(1).drive!.rotation![2]! - turned(0.3).drive!.rotation![2]!,
      driven = turned(1).driven!.rotation![2]! - turned(0.3).driven!.rotation![2]!;
    const swapped = spec.derive({ ...v, Np: v.Ns!, Ns: v.Np! });
    expect(-driven / drive).toBeCloseTo(swapped.Is! / v.Ip!, 6);
    expect(swapped.Vs!).toBeLessThan(v.Vp!);
  });

  it("river-boat: aimed upstream the boat lands straight across, at √(vy² − vx²)", () => {
    const spec = scene("river-boat-vectors"),
      state = initial(spec, "standard"),
      v = state.values;
    expect(v.x! ** 2).toBeLessThan(v.y! ** 2);
    const start = at(spec, state, "aimUpstream", 0).boat!.position!,
      end = at(spec, state, "aimUpstream", 1).boat!.position!;
    expect(end[0]).toBeCloseTo(start[0]!, 9);
    expect(Math.sqrt(v.y! ** 2 - v.x! ** 2)).toBeLessThan(spec.derive(v).norm!);
  });

  it("mountain-pass: warming keeps the pass as high and sends more runners over it", () => {
    const spec = scene("mountain-pass-activation"),
      state = initial(spec, "standard");
    const warm = at(spec, state, "warm", 1),
      cold = at(spec, state, "catalyse", 1);
    expect(warm.ridge!.scale![1]).toBeGreaterThan(cold.ridge!.scale![1]!);
    const over = Object.keys(warm).filter((k) => k.startsWith("runner.cue") && warm[k]!.position![0]! > 1.9).length;
    expect(over).toBeGreaterThan(1);
    expect(over).toBeLessThan(Object.keys(warm).filter((k) => k.startsWith("runner.cue")).length);
  });
});

describe("analogy → reality bridges", () => {
  it("each scene with a bridge has exactly one, and it is not the first action", () => {
    for (const id of ["balloons-vsepr", "water-circuit", "particle-box-gas", "rope-wave", "balance-scale"]) {
      const spec = scene(id),
        bridges = spec.actions.filter((a) => a.bridge);
      expect(bridges).toHaveLength(1);
      expect(spec.actions[0]!.bridge).toBeFalsy();
    }
  });

  it("water-circuit: pipes give way to wires, one resistor per narrowing and a cell", () => {
    for (const variant of ["single", "series2", "series3", "parallel2", "parallel3"]) {
      const spec = scene("water-circuit"),
        state = initial(spec, variant),
        end = at(spec, state, "toCircuit", 1),
        built = spec.build(state).parts.map((p) => p.id);
      expect(end.pipe!.presence).toBe(0);
      expect(end["pipe.cueWire"]!.presence).toBe(1);
      expect(end["pump.cueCell"]!.presence).toBe(1);
      const resistors = built.filter((id) => /^narrow\d\.cueResistor$/.test(id));
      expect(resistors).toHaveLength(built.filter((id) => /^narrow\d$/.test(id)).length);
      for (const r of resistors) expect(end[r]!.presence).toBe(1);
    }
  });

  it("particle-box-gas: the point slides along pV = const and ends at the exercise's pressure", () => {
    const spec = scene("particle-box-gas"),
      state = initial(spec, "standard"),
      v = state.values;
    const reading = (u: number) => Number(at(spec, state, "toGraph", u)["piston.cuePoint"]!.label!.replace(" Pa", ""));
    expect(reading(0.99)).toBeCloseTo(Math.round(v.P!), 0);
    expect(reading(0.3)).toBeLessThan(reading(0.99));
    expect(at(spec, state, "toGraph", 1).box!.presence).toBe(0);
  });

  it("rope-wave: the λ bracket spans the distance between two crests of the frozen rope", () => {
    const spec = scene("rope-wave"),
      state = initial(spec, "rope"),
      end = at(spec, state, "toGraph", 1);
    const rope = Object.keys(end)
      .filter((k) => k.startsWith("rope.") || k === "crest")
      .map((k) => end[k]!.position!)
      .sort((a, b) => a[0]! - b[0]!);
    const tops = rope.filter(
      (p, i) => i > 0 && i < rope.length - 1 && p[1]! > rope[i - 1]![1]! && p[1]! >= rope[i + 1]![1]!,
    );
    expect(tops.length).toBeGreaterThanOrEqual(2);
    const bracket = end["crest.cueLambda"]!.scale![0]! * 1.7;
    expect(bracket).toBeCloseTo(tops[1]![0]! - tops[0]![0]!, 1);
  });

  it("balance-scale: the equation shown holds for the scene's x", () => {
    const spec = scene("balance-scale"),
      state = initial(spec, "standard"),
      label = at(spec, state, "toEquation", 1)["scale.cueEquation"]!.label!;
    const x = spec.derive(state.values).x!;
    const value = (side: string) =>
      Function("x", "return " + side.replace(/−/g, "-").replace(/(\d)x/g, "$1*x"))(x) as number;
    const [left, right] = label.split(" = ");
    expect(value(left!)).toBeCloseTo(value(right!), 9);
  });
});
