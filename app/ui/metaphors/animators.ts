import * as T from "three";
import type { MetaphorFrame, MetaphorScene } from "@core/metaphors/types";
import { vector } from "./sceneObjects";
export function animator(scene: MetaphorScene, group: T.Group, sync?: () => void, reduced = false) {
  const base = new Map(scene.parts.map((p) => [p.id, p]));
  const curves = new Map<string, T.CatmullRomCurve3>();
  for (const p of scene.parts)
    if (p.primitive.kind === "tube") curves.set(p.id, new T.CatmullRomCurve3(p.primitive.path.map(vector)));
  return (frame: MetaphorFrame) => {
    for (const mesh of group.children) {
      const p = base.get(mesh.name);
      if (!p) continue;
      let id = p.id;
      while (!(id in frame.parts) && id.includes(".")) id = id.slice(0, id.lastIndexOf("."));
      const f = frame.parts[id] ?? {};
      const origin = base.get(id)?.position ?? p.position;
      mesh.position.copy(vector(p.position));
      if (f.position) mesh.position.add(vector(f.position).sub(vector(origin)));
      mesh.rotation.set(...(p.rotation ?? [0, 0, 0]));
      if (f.angle) mesh.rotation.z += f.angle;
      mesh.scale.set(...(f.scale ?? [1, 1, 1]));
      if (p.pivot && f.rotation && f.position) {
        const q = new T.Quaternion().setFromEuler(new T.Euler(...f.rotation));
        mesh.position
          .copy(vector(p.position))
          .sub(vector(p.pivot))
          .multiply(mesh.scale)
          .applyQuaternion(q)
          .add(vector(f.position));
        mesh.quaternion.premultiply(q);
      }
      if (f.level !== undefined) mesh.scale.y = f.level;
      mesh.visible = f.visible !== false;
      if (mesh instanceof T.InstancedMesh && p.primitive.kind === "particles") {
        const path = curves.get(p.primitive.path);
        if (!path) continue;
        const m = new T.Matrix4();
        for (let i = 0; i < mesh.count; i++) {
          const fraction = reduced ? (i + 0.5) / mesh.count : (i / mesh.count + (f.offset ?? 0) + 100) % 1;
          if (reduced)
            m.makeRotationFromQuaternion(
              new T.Quaternion().setFromUnitVectors(new T.Vector3(0, 1, 0), path.getTangentAt(fraction)),
            );
          mesh.setMatrixAt(i, m.setPosition(path.getPointAt(fraction)));
        }
        mesh.instanceMatrix.needsUpdate = true;
        mesh.frustumCulled = false;
      }
    }
    sync?.();
  };
}
