import { createHash } from "node:crypto";
import reference from "./fixtures/endpoints.json";
import { it, expect } from "vitest";
import { MetaphorCatalog } from "./catalog";
import { initial } from "./spec";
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
          .update(JSON.stringify([state.values, poses]))
          .digest("hex");
      }
    }
  expect(MetaphorCatalog.all()).toHaveLength(91);
  expect(results).toEqual(reference);
});
