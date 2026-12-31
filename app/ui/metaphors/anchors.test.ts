import { it, expect } from "vitest";
import { Group, OrthographicCamera } from "three";
import { translatorFor } from "@core/i18n";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { initial } from "@core/metaphors/spec";
import { labels, project } from "./anchors";
it("projects the turned anchor to screen pixels", () => {
  const camera = new OrthographicCamera(-1, 1, 1, -1, 0.1, 10);
  const group = new Group();
  group.position.z = -2;
  group.rotation.y = Math.PI / 2;
  expect(project([0, 0.5, 0.5], group, camera, 800, 400)).toEqual({ x: 600, y: 100 });
});

it("writes one sign before the angle of SF6, never two (seen on 2026-12-31)", () => {
  const spec = MetaphorCatalog.byId("balloons-vsepr")!;
  const rows = (angle: string) => {
    const state = { ...initial(spec, "AX6"), readouts: { angle } };
    return labels(spec, state, spec.build(state), translatorFor("pt-PT", "macos"), null, { angle: "θ" }).map(
      (r) => r.text,
    );
  };
  expect(rows("≈ 90°").join()).toContain("θ ≈ 90°");
  expect(rows("90°").join()).toContain("θ = 90°");
});
