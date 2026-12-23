import * as props from "./props";
import { scene, type Options } from "./sceneKit";
import type { MetaphorFrame, MetaphorState, Point } from "./types";
type ObjectPose = {
  id: string;
  shape: keyof typeof props;
  position: Point;
  scale: Point;
  rotation: Point;
  presence: number;
  options: Options;
};
export function place(
  id: string,
  shape: keyof typeof props,
  x = 0,
  y = 0,
  z = 0,
  size: number | Point = 1,
  angle: number | Point = 0,
  presence: boolean | number = 1,
  options: Options = {},
): ObjectPose {
  return {
    id,
    shape,
    position: [x, y, z],
    scale: typeof size === "number" ? [size, size, size] : size,
    rotation: typeof angle === "number" ? [0, 0, angle] : angle,
    presence: Math.max(0, Math.min(1, Number(presence))),
    options,
  };
}
// A pose is sampled directly, so seeking and reduced motion require no physics history.
export function compose(
  layout: (state: MetaphorState, action: string, u: number, linear: number) => ObjectPose[],
  view?: (variant: string) => { yaw: number; pitch: number } | undefined,
) {
  return {
    build(state: MetaphorState) {
      const camera = view?.(state.variant);
      return scene(
        layout(state, "", 0, 0).flatMap(({ id, shape, position, options }) =>
          props[shape]({ ...options, id, at: position }).map((p) => ({ ...p, pivot: position })),
        ),
        camera?.yaw,
        camera?.pitch,
      );
    },
    animate(state: MetaphorState, action: string, u: number, linear: number) {
      const parts: MetaphorFrame["parts"] = {};
      for (const { id, position, scale, rotation, presence, options } of layout(state, action, u, linear))
        // Temporary guides are built once but absent from the settled exercise.
        if (!id.includes(".cue") || presence > 0)
          parts[id] = { position, scale, rotation, presence, draw: options.draw, label: options.label };
      return parts;
    },
  };
}
