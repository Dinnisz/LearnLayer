import { it, expect, vi } from "vitest";
import { Mesh, LineSegments, InstancedMesh } from "three";
import { objects } from "./sceneObjects";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { initial } from "@core/metaphors/spec";
for (const spec of MetaphorCatalog.all())
  for (const variant of spec.variants)
    it(spec.id + " " + variant, () => {
      const scene = spec.build(initial(spec, variant));
      const { group, dispose } = objects(scene);
      let calls = 0,
        triangles = 0,
        instances = 0;
      const resources = new Set<{ dispose(): void }>();
      group.traverse((m) => {
        if (!(m instanceof Mesh || m instanceof LineSegments)) return;
        calls++;
        expect(scene.parts.some((p) => p.id === m.name)).toBe(true);
        resources.add(m.geometry);
        resources.add(m.material);
        if (m instanceof InstancedMesh) instances += m.count;
        if (m instanceof Mesh)
          triangles +=
            ((m.geometry.index?.count ?? m.geometry.attributes.position.count) / 3) *
            (m instanceof InstancedMesh ? m.count : 1);
      });
      console.log("budget", spec.id, variant, triangles, calls);
      expect(calls).toBeLessThanOrEqual(60);
      expect(triangles).toBeLessThanOrEqual(40000);
      expect(instances).toBeLessThanOrEqual(400);
      const spies = [...resources].map((r) => vi.spyOn(r, "dispose"));
      dispose();
      spies.forEach((s) => expect(s).toHaveBeenCalledOnce());
    });
