import { it, expect } from "vitest";
import * as props from "./props";
import { cost } from "./sceneKit";
for (const [id, create] of Object.entries(props))
  it(id, () => {
    const pieces = create();
    expect(pieces).toEqual(create());
    expect(pieces[0].id).toBe(id);
    expect(new Set(pieces.map((p) => p.id)).size).toBe(pieces.length);
    for (const p of pieces) {
      expect(p.anchor.every(Number.isFinite)).toBe(true);
      expect(p.triangles).toBe(cost(p.primitive));
      expect(p.triangles).toBeGreaterThan(0);
    }
  });
