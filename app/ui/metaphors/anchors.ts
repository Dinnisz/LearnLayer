import * as T from "three";
import type { MetaphorScene, MetaphorSpec, MetaphorState, Point } from "@core/metaphors/types";
import type { Translator } from "@core/i18n";
import { Figure3DFraming } from "@core/illustrations/figure3DFraming";
import { vector } from "./sceneObjects";
export function project(p: Point, root: T.Object3D, camera: T.Camera, w: number, h: number) {
  const v = root.localToWorld(vector(p)).project(camera);
  return { x: ((1 + v.x) * w) / 2, y: ((1 - v.y) * h) / 2 };
}
export type Extent = { center: T.Vector3; corners: T.Vector3[] };
/**
 * Adds the corners of every drawn piece's own box to `points`, in the group's frame: a close outline of the figure
 * (one box around a star-shaped figure would frame mostly empty corners).
 */
export function addOutline(group: T.Object3D, points: T.Vector3[], only?: string | null) {
  group.updateMatrixWorld(true);
  const inverse = group.matrixWorld.clone().invert();
  const m = new T.Matrix4();
  group.traverse((o) => {
    if (!(o instanceof T.Mesh) || !o.visible || !o.geometry || o.name.includes(".cue")) return;
    if ((o.userData.presence ?? 1) < 0.05 || o.parent?.name === "effects") return;
    if (only && o.name !== only && !o.name.startsWith(only + ".")) return;
    if (!o.geometry.boundingBox) o.geometry.computeBoundingBox();
    const { min, max } = o.geometry.boundingBox!;
    if (!Number.isFinite(min.x)) return;
    m.multiplyMatrices(inverse, o.matrixWorld);
    for (let i = 0; i < 8; i++)
      points.push(new T.Vector3(i & 1 ? max.x : min.x, i & 2 ? max.y : min.y, i & 4 ? max.z : min.z).applyMatrix4(m));
  });
  return points;
}
export function extentOf(points: T.Vector3[]): Extent | undefined {
  if (!points.length) return undefined;
  const center = new T.Box3().setFromPoints(points).getCenter(new T.Vector3());
  const step = Math.max(1, Math.floor(points.length / 3000));
  const corners = points.filter((_, i) => i % step === 0).map((p) => p.clone().sub(center));
  return { center, corners };
}
/**
 * The camera distance at which the figure in `extent` fills the middle of the frame (the labels keep the sides), at
 * the exercise view and up to 20° either way of it: the figure is the subject, never a small object in an empty room.
 */
export function fitDistance(scene: MetaphorScene, aspect: number, pitch: number, extent: Extent) {
  const tanV = Math.tan((35 * Math.PI) / 360) * 0.86,
    tanH = Math.tan((35 * Math.PI) / 360) * aspect * 0.62;
  const cosP = Math.cos(pitch),
    sinP = Math.sin(pitch);
  let distance = 3;
  for (let step = -2; step <= 2; step++) {
    const yaw = scene.camera.yaw + (step * Math.PI) / 18;
    const cosY = Math.cos(yaw),
      sinY = Math.sin(yaw);
    for (const { x: x0, y: y0, z: z0 } of extent.corners) {
      const x = cosY * x0 + sinY * z0;
      const z1 = -sinY * x0 + cosY * z0;
      const y = cosP * y0 - sinP * z1;
      const z = sinP * y0 + cosP * z1;
      distance = Math.max(distance, z + Math.abs(x) / tanH, z + Math.abs(y) / tanV);
    }
  }
  return Math.min(distance, 14);
}
export function cameraFor(scene: MetaphorScene, w: number, h: number, pitch = scene.camera.pitch) {
  const camera = new T.PerspectiveCamera(35, w / h, 0.05, 60);
  const points = scene.parts
    .filter((p) => !p.id.includes(".cue"))
    .flatMap((p) =>
      p.primitive.kind === "tube"
        ? p.primitive.path.map((v) => vector(v).add(vector(p.position)).toArray())
        : [p.position],
    );
  camera.position.z = Figure3DFraming.distance(points, pitch, w / h, 35, Math.max(8.65, (12 * h) / w));
  camera.updateMatrixWorld();
  return camera;
}
export function labels(
  spec: MetaphorSpec,
  state: MetaphorState,
  scene: MetaphorScene,
  t: Translator,
  focus?: string | null,
  symbols: Record<string, string> = {},
) {
  const rows = spec.mapping.flatMap((m) => {
    const id = spec.parts.find((p) => p.labelKey === m.thingKey)?.id;
    // A temporary cue (which fades once its moment passes) never carries the label when a lasting piece can.
    const part =
      scene.parts.find((p) => p.id === id) ??
      scene.parts.find((p) => p.id.startsWith(id + ".") && !p.id.includes(".cue")) ??
      scene.parts.find((p) => p.id.startsWith(id + "."));
    if (!part || !id) return [];
    const val = m.param && state.readouts[m.param];
    return [
      {
        id,
        part,
        // The exercise's own letter ties the thing to the equation: «Saco ↔ Incógnita x = 2».
        text:
          t(m.thingKey) +
          " ↔ " +
          t(m.conceptKey) +
          (m.param && symbols[m.param] ? " " + symbols[m.param] + (val ? " = " + val : "") : val ? " · " + val : ""),
        priority: id === focus ? 3 : val ? 2 : m.param ? 1 : 0,
      },
    ];
  });
  return rows.sort((a, b) => b.priority - a.priority);
}
/**
 * The screen rectangle of a part and its pieces (`id` or `id.*`), skipping fading cues: where the focus ring goes.
 * Writes into `out` and returns false when nothing of the part is drawn. Allocates nothing per call.
 */
const corner = new T.Vector3();
export function screenBox(
  group: T.Object3D,
  id: string,
  camera: T.Camera,
  w: number,
  h: number,
  out: { x0: number; y0: number; x1: number; y1: number },
) {
  out.x0 = out.y0 = Infinity;
  out.x1 = out.y1 = -Infinity;
  for (const o of group.children) {
    if (!(o instanceof T.Mesh) || o instanceof T.InstancedMesh || !o.visible) continue;
    if ((o.name !== id && !o.name.startsWith(id + ".")) || o.name.includes(".cue")) continue;
    if ((o.userData.presence ?? 1) < 0.5) continue;
    if (!o.geometry.boundingBox) o.geometry.computeBoundingBox();
    const { min, max } = o.geometry.boundingBox!;
    if (!Number.isFinite(min.x)) continue;
    for (let i = 0; i < 8; i++) {
      corner.set(i & 1 ? max.x : min.x, i & 2 ? max.y : min.y, i & 4 ? max.z : min.z);
      corner.applyMatrix4(o.matrixWorld).project(camera);
      const x = ((1 + corner.x) * w) / 2,
        y = ((1 - corner.y) * h) / 2;
      out.x0 = Math.min(out.x0, x);
      out.x1 = Math.max(out.x1, x);
      out.y0 = Math.min(out.y0, y);
      out.y1 = Math.max(out.y1, y);
    }
  }
  return out.x1 > out.x0;
}
