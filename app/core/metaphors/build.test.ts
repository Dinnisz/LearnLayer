import { it, expect } from "vitest";
import { initial } from "./spec";
import { MetaphorCatalog } from "./catalog";
for (const spec of MetaphorCatalog.all())
  for (const variant of spec.variants)
    it(spec.id + " " + variant, () => {
      const state = initial(spec, variant),
        scene = spec.build(state);
      expect(scene).toEqual(spec.build(state));
      expect(new Set(scene.parts.map((p) => p.id)).size).toBe(scene.parts.length);
      for (const p of scene.parts) {
        expect(
          spec.parts.some((s) => p.id.split(".")[0] === s.id),
          p.id,
        ).toBe(true);
        for (const point of [p.position, p.anchor])
          point.forEach((v, i) => expect(v >= scene.bounds.min[i] && v <= scene.bounds.max[i], p.id).toBe(true));
      }
      for (const a of spec.actions) {
        const frames = [0, a.seconds / 2, a.seconds].map((t) => spec.simulate(state, a.id, t));
        expect(frames[2].settled).toBe(true);
        expect(frames[2]).toEqual(spec.simulate(state, a.id, 2 * a.seconds));
        expect(JSON.stringify([scene, frames])).not.toContain("null");
      }
    });
