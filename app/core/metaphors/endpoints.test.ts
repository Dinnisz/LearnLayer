import { createHash } from "node:crypto";
import reference from "./fixtures/endpoints.json";
import { it, expect } from "vitest";
import { MetaphorCatalog } from "./catalog";
import { initial } from "./spec";
/**
 * Math.sin, Math.exp and the like differ in the last bits between systems. Poses are compared to about nine decimals,
 * and very large or very small quantities (Avogadro's number, Planck's constant) to ten digits.
 */
const settled = (_key: string, v: unknown) => {
  if (typeof v !== "number") return v;
  const size = Math.abs(v);
  if (size > 1234.5 || (size > 0 && size < 1e-20)) return Number(v.toPrecision(10));
  // The offset keeps a value ending in half a unit off the edge between two roundings.
  return Math.round(v * 1e9 + 0.137);
};

it("preserves every settled pose and value from a886d85b", () => {
  const results: Record<string, string> = {};
  for (const spec of MetaphorCatalog.all())
    for (const variant of spec.variants) {
      const state = initial(spec, variant);
      for (const a of spec.actions) {
        const frame = spec.simulate(state, a.id, a.seconds);
        const poses = Object.entries(frame.parts).map(([id, f]) => [
          id,
          f.position,
          f.rotation,
          f.scale,
          f.angle,
          f.level,
          f.offset,
          f.flow,
          f.label,
          f.presence ?? 1,
        ]);
        results[[spec.id, variant, a.id].join("/")] = createHash("sha256")
          .update(JSON.stringify([state.values, poses], settled))
          .digest("hex");
      }
    }
  expect(MetaphorCatalog.all()).toHaveLength(91);
  expect(results).toEqual(reference);
});

it("can seek backwards across every action, with finite poses and bounded opacity", () => {
  for (const spec of MetaphorCatalog.all())
    for (const variant of spec.variants) {
      const state = initial(spec, variant);
      for (const action of spec.actions) {
        const sample = (u: number) =>
          JSON.stringify(spec.simulate(state, action.id, u * action.seconds), (key, v) => {
            if (typeof v === "number" && (!Number.isFinite(v) || (key === "presence" && (v < 0 || v > 1))))
              throw Error([spec.id, variant, action.id, u, key, v].join("/"));
            return v;
          });
        const times = [0, 0.12, 0.33, 0.5, 0.75, 0.93, 1];
        const frames = times.map(sample);
        expect(times.reverse().map(sample)).toEqual(frames.reverse());
      }
    }
});
