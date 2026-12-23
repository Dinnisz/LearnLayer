import { expect, it } from "vitest";
import { Mesh, PerspectiveCamera } from "three";
import { animator, framing } from "./animators";
import { objects } from "./sceneObjects";
import { scene, ball } from "@core/metaphors/sceneKit";

it("blends on the short arc and isolates the opacity of matching materials", () => {
  const s = scene([{ ...ball("a", [0, 0, 0], 0.4, "solid"), pivot: [0, 0, 0] }, ball("b", [1, 0, 0], 0.4, "solid")]);
  const { group, sync, dispose } = objects(s);
  const draw = animator(s, group, sync);
  const a = group.children[0] as Mesh,
    b = group.children[1] as Mesh;
  const pose = (x: number) => ({
    settled: false,
    parts: {
      a: {
        position: [x, 0, 0] as [number, number, number],
        rotation: [0, 0, x * 3] as [number, number, number],
        presence: (1 + x) / 2,
      },
    },
  });
  draw(pose(1), pose(-1), 0.5);
  expect(a.position.x).toBeCloseTo(0);
  expect(Math.abs(a.quaternion.z)).toBeCloseTo(1);
  expect(a.material).toMatchObject({ opacity: 0.5 });
  expect(b.material).toMatchObject({ opacity: 1 });
  draw(pose(-1));
  expect(a.visible).toBe(false);
  const camera = new PerspectiveCamera();
  framing(s, group, camera, { focus: "a", dolly: 1, orbit: 180 }, 0.5);
  expect(camera.zoom).toBe(1.15);
  expect(group.rotation.y - s.camera.yaw).toBeCloseTo(Math.PI / 15);
  dispose();
});
