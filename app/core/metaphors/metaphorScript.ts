import type { LessonBeat } from "../lesson/mascotLesson";
import { standingAction, type Review } from "./metaphorLesson";
import type { MetaphorState, BeatScene, MetaphorFrame } from "./types";
import { registry } from "./registry";
import { initial } from "./spec";
export interface Moment {
  id: string;
  state: MetaphorState;
  scene: BeatScene;
  limit: string | null;
  progress?: number;
  duration?: number;
  start?: MetaphorFrame;
  yaw?: number | null;
  symbols: Record<string, string>;
  /** The line being said with this scene: its words light the pieces they name. */
  say?: string;
}
export function moment(
  review: Review | undefined,
  beat: LessonBeat,
  previous: Moment | null,
  continuous = true,
): Moment | null {
  const id = review?.declaration.id;
  if (!id || !review?.state) return null;
  const spec = registry.byId(id);
  if (!spec) return null;
  const limit =
    beat.kind === "limit" ? (spec.breaks.find((b) => b.id === review.declaration.breaks)?.cardKey ?? null) : null;
  // Where the analogy stops, a scene that turns it into the real thing plays by itself: the same place, now the molecule.
  const bridge = limit && !beat.scene ? spec.actions.find((a) => a.bridge) : undefined;
  // An analogy beat that came without a scene (or from a lesson saved before scenes were repaired) still shows it.
  const standing = beat.kind === "analogy" && !beat.scene ? standingAction(spec) : undefined;
  const scene =
    beat.scene ??
    (standing
      ? (previous?.scene ?? { action: standing, part: null, set: [] })
      : bridge && previous?.scene
        ? { action: bridge.id, part: null, set: [] }
        : limit
          ? previous?.scene
          : null);
  if (!scene) return null;
  let state = previous?.state ?? review.state;
  // A structural set confirms the existing pose. Rebuilding it from numeric
  // inputs would drop the verified elements and operation trace.
  if (scene.set.length && review.level === "R0" && (spec.tier !== "E" || state.variant === "rates")) {
    const values = { ...state.values, ...Object.fromEntries(scene.set.map((b) => [b.param, b.value])) };
    state = { ...state, ...initial(spec, state.variant, values, state.readouts as Record<string, string>) };
  }
  if (id === "balloons-vsepr")
    state = {
      ...state,
      previousAction: continuous ? previous?.scene.action : undefined,
      ideal: state.ideal || /109[.,]5/.test(beat.say),
    };
  const symbols = Object.fromEntries(
    review.declaration.bindings
      .filter((b) => review.level === "R0" && /^[\p{L}][\p{L}\p{N}_]{0,12}$/u.test(b.symbol))
      .map((b) => [b.param, b.symbol]),
  );
  return {
    id,
    state,
    scene,
    limit,
    symbols,
    say: beat.say,
    start:
      continuous && previous && previous.id === id
        ? spec.simulate(previous.state, previous.scene.action, Infinity)
        : spec.simulate(state, scene.action === "inflate" ? "inflate" : "", 0),
    progress: beat.scene ? undefined : 1,
    yaw: beat.show.find((s) => s.yaw != null)?.yaw,
  };
}
