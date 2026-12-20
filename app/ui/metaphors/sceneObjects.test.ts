import { it, expect, vi } from "vitest";
import { Mesh, LineSegments, InstancedMesh } from "three";
import { objects } from "./sceneObjects";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { initial } from "@core/metaphors/spec";
for (const spec of MetaphorCatalog.all())
  for (const variant of spec.variants)
    for (const [contrast, reduced] of [
      [false, false],
      [true, false],
      [false, true],
    ])
      it(spec.id + " " + variant + (contrast ? " contrast" : reduced ? " reduced" : ""), () => {
        const scene = spec.build(initial(spec, variant));
        const { group, dispose } = objects(scene, contrast, null, reduced);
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
        expect(triangles).toBeLessThanOrEqual(80000);
        expect(instances).toBeLessThanOrEqual(400);
        const spies = [...resources].map((r) => vi.spyOn(r, "dispose"));
        dispose();
        spies.forEach((s) => expect(s).toHaveBeenCalledOnce());
      });
import { personGeometry } from "./person";
import { person, group as crowd } from "@core/metaphors/props";
import { scene } from "@core/metaphors/sceneKit";
it("keeps all poses within 1500 triangles and batches repeated poses", () => {
  for (const pose of ["stand", "walk", "point"] as const) {
    const g = personGeometry(pose);
    expect(g.index!.count / 3).toBeLessThanOrEqual(1500);
    g.dispose();
  }
  const { group, dispose } = objects(scene([...crowd(), ...person({ at: [2, 0, 0] })]));
  const counts: number[] = [];
  group.traverse((m) => {
    if (m instanceof InstancedMesh && m.geometry.type !== "PlaneGeometry") counts.push(m.count);
  });
  expect(counts.sort()).toEqual([1, 3]);
  dispose();
});
