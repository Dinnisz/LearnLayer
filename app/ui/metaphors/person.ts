import * as T from "three";
import { mergeGeometries } from "three/examples/jsm/utils/BufferGeometryUtils.js";
import type { Pose, Point } from "@core/metaphors/types";
// Roughly five heads tall, hips at 44% of height. All dimensions are local to the pose.
// One indexed mesh per pose, reused across a crowd; the joints are the rounded ends of the limbs.
export function personGeometry(pose: Pose, direction = 1) {
  const shapes: T.BufferGeometry[] = [];
  function limb(a: Point, b: Point, r: number) {
    const start = new T.Vector3(...a),
      end = new T.Vector3(...b),
      axis = end.clone().sub(start);
    const center = start.lerp(end, 0.5);
    shapes.push(
      new T.CapsuleGeometry(r, axis.length(), 2, 7)
        .applyQuaternion(new T.Quaternion().setFromUnitVectors(new T.Vector3(0, 1, 0), axis.normalize()))
        .translate(...center.toArray()),
    );
  }
  const torso = [
    [0, 0.63],
    [0.1, 0.64],
    [0.135, 0.69],
    [0.121, 0.81],
    [0.14, 0.99],
    [0.165, 1.055],
    [0.14, 1.105],
    [0.075, 1.145],
    [0, 1.15],
  ];
  shapes.push(
    new T.LatheGeometry(
      torso.map(([r, y]) => new T.Vector2(r, y)),
      12,
    ).scale(1, 1, 0.71),
  );
  limb([0, 1.1, 0], [0, 1.215, 0], 0.047);
  shapes.push(new T.SphereGeometry(0.14, 14, 10).scale(1, 1.09, 1).translate(0, 1.335, 0));
  for (const i of [-1, 1]) {
    const step = pose === "walk" ? i * direction : 0,
      point = pose === "point" && i === 1;
    const elbow: Point = point ? [0.29, 1.015, 0.06] : [0.216 * i, 0.85, -0.105 * step];
    const hand: Point = point ? [0.48, 1.06, 0.105] : [0.228 * i, 0.62, 0.03 - 0.19 * step];
    limb([i * 0.161, 1.06, 0], elbow, 0.052);
    limb(elbow, hand, 0.043);
    shapes.push(
      new T.SphereGeometry(0.046, 7, 5).scale(1, 1.18, 1).translate(hand[0], hand[1] - (point ? 0 : 0.044), hand[2]),
    );
    if (point) limb(hand, [0.592, 1.091, 0.13], 0.017);
    const knee: Point = [i * 0.085, 0.369, 0.024 + 0.106 * step];
    const foot: Point = [i * 0.094, step < 0 ? 0.12 : 0.071, 0.195 * step];
    limb([i * 0.074, 0.667, 0], knee, 0.068);
    limb(knee, foot, 0.054);
    shapes.push(
      new T.SphereGeometry(0.061, 8, 5).scale(1, 0.66, 1.67).translate(foot[0], foot[1] - 0.03, foot[2] + 0.036),
    );
  }
  const merged = mergeGeometries(shapes);
  shapes.forEach((s) => s.dispose());
  return merged.translate(0, -0.75, 0);
}
