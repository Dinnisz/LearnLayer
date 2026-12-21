import { memo } from "react";
import * as T from "three";
import type { MetaphorScene, MetaphorFrame, Point } from "@core/metaphors/types";
import { SYSTEM_BLUE_DARK } from "../styles/accent";
import { objects } from "./sceneObjects";
import { animator } from "./animators";
import { covers } from "@core/metaphors/pointer";
import { cameraFor, project } from "./anchors";
// Project the same posed meshes. Tubes retain their paths, solid silhouettes use the convex hull.
type XY = { x: number; y: number };
function hull(points: XY[]) {
  const half = (a: XY[]) => {
    const out: XY[] = [];
    for (const p of a) {
      while (out.length >= 2) {
        const b = out.at(-1)!,
          c = out.at(-2)!;
        if ((b.x - c.x) * (p.y - c.y) > (b.y - c.y) * (p.x - c.x)) break;
        out.pop();
      }
      out.push(p);
    }
    return out;
  };
  points.sort((a, b) => a.x - b.x || a.y - b.y);
  return half(points).concat(half(points.reverse()));
}
export const MetaphorPoster = memo(function MetaphorPoster({
  scene,
  frame,
  yaw,
  focus,
  pieces,
  aspect,
  contrast,
}: {
  focus?: string | null;
  /** The pieces of the part in focus to turn blue, when not all of it (pointer.ts). */
  pieces?: readonly string[] | null;
  aspect: number;
  contrast?: boolean;
  scene: MetaphorScene;
  frame: MetaphorFrame;
  yaw: number;
}) {
  const { group, dispose, sync } = objects(scene);
  animator(scene, group, sync)(frame);
  group.rotation.set(scene.camera.pitch, yaw, 0);
  const width = 540 * aspect;
  const camera = cameraFor(scene, width, 540);
  group.updateMatrixWorld();
  const parts = new Map(scene.parts.map((p) => [p.id, p]));
  const paths = group.children
    .slice()
    .sort((a, b) => a.matrixWorld.elements[14] - b.matrixWorld.elements[14])
    .map((obj) => {
      if (obj.visible && parts.get(obj.name)?.primitive.kind === "person") {
        const { x, y } = project(obj.position.toArray(), group, camera, width, 540);
        return (
          <g key={obj.name} transform={`translate(${x} ${y})`} stroke="white" fill="white" strokeLinecap="round">
            <circle cy="-34" r="9" />
            <path d="M0 -19 V6" strokeWidth="17" />
            <path d="M-14 3 L-11 -17 H11 L14 3 M-6 7 V36 M6 7 V36" strokeWidth="7" fill="none" />
          </g>
        );
      }
      if (!obj.visible || !(obj instanceof T.Mesh) || obj instanceof T.InstancedMesh) return null;
      const { primitive: p, look } = parts.get(obj.name)!;
      const pixel = (v: Point) => project(v, obj, camera, width, 540);
      const attr = obj.geometry.attributes.position;
      const ring = p.kind === "torus";
      const coords = ring
        ? Array.from({ length: 49 }, (_, i) => {
            const a = (i * Math.PI) / 24;
            return pixel([p.radius * Math.cos(a), p.radius * Math.sin(a), 0]);
          })
        : p.kind === "tube"
          ? p.path.map(pixel)
          : hull(Array.from({ length: attr.count }, (_, i) => pixel([attr.getX(i), attr.getY(i), attr.getZ(i)])));
      const color = focus && covers(pieces ?? [focus], obj.name) ? SYSTEM_BLUE_DARK : "white";
      return (
        <polyline
          key={obj.name}
          points={coords.map((v) => v.x + "," + v.y).join(" ")}
          fill={ring || p.kind === "tube" ? "none" : color}
          strokeLinejoin="round"
          strokeLinecap="round"
          stroke={color}
          strokeWidth={ring ? Math.max(1.5, p.tube * 185) : p.kind === "tube" ? p.radius * 185 : 1.5}
          opacity={look === "floor" ? 0.1 : contrast ? 1 : look === "faint" ? 0.28 : look === "accent" ? 1 : 0.66}
        />
      );
    });
  dispose();
  return (
    <svg data-ready="poster" viewBox={`0 0 ${width} 540`} width="100%" height="100%">
      {paths}
    </svg>
  );
});
