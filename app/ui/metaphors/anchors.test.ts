import { it, expect } from "vitest";
import { Group, OrthographicCamera } from "three";
import { project } from "./anchors";
it("projects the turned anchor to screen pixels", () => {
  const camera = new OrthographicCamera(-1, 1, 1, -1, 0.1, 10);
  const group = new Group();
  group.position.z = -2;
  group.rotation.y = Math.PI / 2;
  expect(project([0, 0.5, 0.5], group, camera, 800, 400)).toEqual({ x: 600, y: 100 });
});
