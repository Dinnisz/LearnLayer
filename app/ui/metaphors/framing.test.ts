import { it, expect } from "vitest";
import { PerspectiveCamera, Vector3 } from "three";
import { launched } from "@core/metaphors/integrated";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { score } from "@core/metaphors/score";
import { initial } from "@core/metaphors/spec";
import { addOutline, extentOf, fitDistance } from "./anchors";
import { animator } from "./animators";
import { objects } from "./sceneObjects";

// The frame of the lesson's stage: 960 × 600, the sentence over its last tenth.
const aspect = 1.6;
for (const id of launched)
  it(id + " fills the frame, is never cut and stays above the sentence", () => {
    const spec = MetaphorCatalog.byId(id)!;
    const state = initial(spec, spec.variants[0]);
    const scene = spec.build(state);
    const { group, sync, dispose } = objects(scene, false, null, false, id);
    const update = animator(scene, group, sync);
    for (const name of new Set(score(id, state.variant)!.shots.map((s) => s.action))) {
      const action = spec.actions.find((a) => a.id === name)!;
      group.position.set(0, 0, 0);
      group.rotation.set(0, 0, 0);
      const points: Vector3[] = [];
      for (const k of [0, 0.25, 0.5, 0.75, 1]) {
        update(spec.simulate(state, name, k * action.seconds));
        addOutline(group, points);
      }
      const extent = extentOf(points)!;
      const camera = new PerspectiveCamera(35, aspect, 0.05, 60);
      camera.position.z = fitDistance(scene, aspect, scene.camera.pitch, extent);
      camera.updateMatrixWorld();
      group.rotation.set(scene.camera.pitch, scene.camera.yaw, 0);
      group.position.copy(extent.center).applyEuler(group.rotation).negate();
      let [left, right, bottom, top] = [1, -1, 1, -1];
      // Every tenth of the action, not only the poses the frame was measured from.
      for (let k = 0; k <= 1.0001; k += 0.1) {
        update(spec.simulate(state, name, k * action.seconds));
        group.updateMatrixWorld(true);
        for (const p of addOutline(group, [])) {
          const v = p.applyMatrix4(group.matrixWorld).project(camera);
          left = Math.min(left, v.x);
          right = Math.max(right, v.x);
          bottom = Math.min(bottom, v.y);
          top = Math.max(top, v.y);
        }
      }
      // The view is raised by 6 % of its height to leave room for the sentence.
      const raise = 0.12;
      expect(top + raise, name + " top").toBeLessThan(1);
      expect(bottom + raise, name + " bottom").toBeGreaterThan(-0.8);
      expect(Math.max(Math.abs(left), right), name + " sides").toBeLessThan(1);
      expect(Math.max((top - bottom) / 2, (right - left) / 2), name + " size").toBeGreaterThan(0.55);
    }
    dispose();
  });
