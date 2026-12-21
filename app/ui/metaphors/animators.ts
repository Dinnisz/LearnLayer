import * as T from "three";
import type { MetaphorFrame, MetaphorScene, ActionSpec } from "@core/metaphors/types";
import { easeOut, entranceAt } from "@core/metaphors/motion";
import { vector } from "./sceneObjects";

const hidden = { presence: 0 };
const empty: MetaphorFrame["parts"][string] = {};
const up = new T.Vector3(0, 1, 0);
export function animator(scene: MetaphorScene, group: T.Group, sync?: () => void, reduced = false) {
  const base = new Map(scene.parts.map((p) => [p.id, p]));
  const curves = new Map<string, T.CatmullRomCurve3>();
  for (const p of scene.parts)
    if (p.primitive.kind === "tube") curves.set(p.id, new T.CatmullRomCurve3(p.primitive.path.map(vector)));
  const m = new T.Matrix4(),
    q = new T.Quaternion(),
    euler = new T.Euler(),
    delta = new T.Vector3(),
    position = new T.Vector3(),
    scale = new T.Vector3(),
    rotation = new T.Quaternion();
  // Entrance order: whole objects (the part before the first dot) from the floor up, then left to right.
  const roots = new Map<string, [number, number]>();
  for (const p of scene.parts) {
    const key = p.id.split(".")[0];
    const at = p.pivot ?? p.position;
    const seen = roots.get(key);
    if (!seen || at[1] < seen[0]) roots.set(key, [at[1], at[0]]);
  }
  const order = [...roots.entries()].sort((a, b) => a[1][0] - b[1][0] || a[1][1] - b[1][1]).map(([k]) => k);
  const updates = group.children.flatMap((mesh) => {
    const p = base.get(mesh.name);
    if (!p) return [];
    const ids = [p.id];
    while (ids[ids.length - 1].includes(".")) {
      const id = ids[ids.length - 1];
      ids.push(id.slice(0, id.lastIndexOf(".")));
    }
    const cue = ids.find((id) => id.split(".").at(-1)?.startsWith("cue"));
    const rank = Math.max(0, order.indexOf(p.id.split(".")[0]));
    const path = p.primitive.kind === "particles" ? curves.get(p.primitive.path) : undefined;
    const samples =
      path && reduced && mesh instanceof T.InstancedMesh
        ? Array.from({ length: mesh.count }, (_, i) => {
            const t = (i + 0.5) / mesh.count;
            return new T.Matrix4()
              .makeRotationFromQuaternion(q.setFromUnitVectors(up, path.getTangentAt(t)))
              .setPosition(path.getPointAt(t));
          })
        : null;
    function apply(frame: MetaphorFrame) {
      let id = p!.id;
      for (let i = 0; i < ids.length; i++)
        if (frame.parts[ids[i]]) {
          id = ids[i];
          break;
        }
      const f = cue ? (frame.parts[cue] ?? hidden) : (frame.parts[id] ?? empty);
      const origin = base.get(id)?.position ?? p!.position;
      mesh.position.fromArray(p!.position);
      if (f.position) mesh.position.sub(delta.fromArray(origin)).add(delta.fromArray(f.position));
      const r = p!.rotation;
      mesh.rotation.set(r?.[0] ?? 0, r?.[1] ?? 0, (r?.[2] ?? 0) + (f.angle ?? 0));
      if (f.scale) mesh.scale.fromArray(f.scale);
      else mesh.scale.setScalar(1);
      if (f.level !== undefined) mesh.scale.y = f.level;
      const presence = f.presence ?? 1;
      mesh.scale.multiplyScalar(0.6 + 0.4 * easeOut(presence));
      if (p!.pivot && f.rotation && f.position) {
        const a = f.rotation;
        q.setFromEuler(euler.set(a[0], a[1], a[2]));
        mesh.position
          .fromArray(p!.position)
          .sub(delta.fromArray(p!.pivot))
          .multiply(mesh.scale)
          .applyQuaternion(q)
          .add(delta.fromArray(f.position));
        mesh.quaternion.premultiply(q);
      }
      return f;
    }
    return (frame: MetaphorFrame, prev: MetaphorFrame | undefined, mix: number, enter: number) => {
      let prior = empty;
      if (prev && mix < 1) {
        prior = apply(prev);
        position.copy(mesh.position);
        scale.copy(mesh.scale);
        rotation.copy(mesh.quaternion);
      }
      const f = apply(frame);
      if (prev && mix < 1) {
        mesh.position.lerp(position, 1 - mix);
        mesh.scale.lerp(scale, 1 - mix);
        mesh.quaternion.slerp(rotation, 1 - mix);
      }
      const arrive = enter === Infinity ? 1 : entranceAt(enter, rank, order.length);
      if (arrive < 1) {
        // Grow the whole object about its pivot, so its pieces stay together.
        const k = 0.6 + 0.4 * arrive;
        mesh.scale.multiplyScalar(k);
        if (p.pivot) mesh.position.sub(delta.fromArray(p.pivot)).multiplyScalar(k).add(delta);
      }
      const presence = T.MathUtils.lerp(prior.presence ?? 1, f.presence ?? 1, mix) * arrive;
      mesh.visible = presence !== 0;
      mesh.userData.presence = presence;
      if (p.primitive.kind === "person")
        mesh.userData.stride = reduced ? 0 : T.MathUtils.lerp(prior.stride ?? 0, f.stride ?? 0, mix);
      // Read each time: the piece's materials change when the blue moves to it (sceneObjects.pointAt).
      const mat = mesh.userData.solid as T.Material | undefined,
        fade = mesh.userData.fade as T.Material | undefined;
      if (mat && fade && mesh instanceof T.Mesh) {
        fade.opacity = mat.opacity * presence;
        mesh.material = presence === 1 ? mat : fade;
      }
      if (mesh instanceof T.Mesh && p.primitive.kind === "tube") {
        const draw = T.MathUtils.lerp(prior.draw ?? 1, f.draw ?? 1, mix);
        mesh.geometry.setDrawRange(0, Math.round((draw * mesh.geometry.index!.count) / 3) * 3);
      }
      if (mesh instanceof T.InstancedMesh && path) {
        const offset = T.MathUtils.lerp(prior.offset ?? 0, f.offset ?? 0, mix);
        for (let i = 0; i < mesh.count; i++) {
          mesh.setMatrixAt(
            i,
            samples ? samples[i] : m.setPosition(path.getPointAt((i / mesh.count + offset + 100) % 1, delta)),
          );
        }
        mesh.instanceMatrix.needsUpdate = true;
        mesh.frustumCulled = false;
      }
    };
  });
  // `enter`: seconds since the figure appeared, or Infinity once it has settled (and for posters and reduced motion).
  return (frame: MetaphorFrame, prev?: MetaphorFrame, mix = 1, enter = Infinity) => {
    for (let i = 0; i < updates.length; i++) updates[i](frame, prev, mix, enter);
    sync?.();
  };
}

export function framing(
  scene: MetaphorScene,
  group: T.Group,
  camera: T.PerspectiveCamera,
  move: ActionSpec["camera"],
  u: number,
  yaw = scene.camera.yaw,
  pitch = scene.camera.pitch,
) {
  // Return to the exercise view as the action settles.
  const amount = Math.sin(Math.PI * u) ** 2;
  const orbit = T.MathUtils.clamp(move?.orbit ?? 0, -12, 12) * amount;
  const origin = scene.camera.yaw;
  group.rotation.set(
    T.MathUtils.clamp(pitch, Math.PI / 12, Math.PI / 3),
    origin +
      T.MathUtils.clamp(
        yaw - origin + T.MathUtils.degToRad(orbit),
        -T.MathUtils.degToRad(70),
        T.MathUtils.degToRad(70),
      ),
    0,
  );
  camera.zoom = 1 + T.MathUtils.clamp(move?.dolly ?? 0, 0, 0.15) * amount;
  const distance = camera.position.z;
  const target = move?.focus && group.getObjectByName(move.focus);
  if (target)
    camera.position
      .copy(target.position)
      .applyQuaternion(group.quaternion)
      .multiplyScalar(amount * 0.16)
      .setZ(distance);
  else camera.position.set(0, 0, camera.position.z);
  camera.updateProjectionMatrix();
}
