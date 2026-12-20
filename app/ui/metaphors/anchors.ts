import * as T from "three";
import type { MetaphorScene, MetaphorSpec, MetaphorState, Point } from "@core/metaphors/types";
import type { Translator } from "@core/i18n";
import { Figure3DFraming } from "@core/illustrations/figure3DFraming";
import { vector } from "./sceneObjects";
export function project(p: Point, root: T.Object3D, camera: T.Camera, w: number, h: number) {
  const v = root.localToWorld(vector(p)).project(camera);
  return { x: ((1 + v.x) * w) / 2, y: ((1 - v.y) * h) / 2 };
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
) {
  const rows = spec.mapping.flatMap((m) => {
    const id = spec.parts.find((p) => p.labelKey === m.thingKey)?.id;
    const part = scene.parts.find((p) => p.id === id) ?? scene.parts.find((p) => p.id.startsWith(id + "."));
    if (!part || !id) return [];
    const val = m.param && state.readouts[m.param];
    return [
      {
        id,
        part,
        text: t(m.thingKey) + " ↔ " + t(m.conceptKey) + (val ? " · " + val : ""),
        priority: id === focus ? 3 : val ? 2 : m.param ? 1 : 0,
      },
    ];
  });
  return rows.sort((a, b) => b.priority - a.priority);
}
