import type { LessonBeat } from "../lesson/mascotLesson";
import type { Review } from "./metaphorLesson";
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
  mistake?: string | null;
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
  const scene = beat.scene;
  if (review.playable === false || (review.level !== "R0" && !review.illustration)) return null;
  if (!scene) return null;
  let state = previous?.state ?? review.state;
  // A structural set confirms the existing pose. Rebuilding it from numeric
  // inputs would drop the verified elements and operation trace.
  if (scene.set.length && review.level === "R0" && (spec.tier !== "E" || state.variant === "rates")) {
    const values = { ...state.values, ...Object.fromEntries(scene.set.map((b) => [b.param, b.value])) };
    state = { ...state, ...initial(spec, state.variant, values, state.readouts as Record<string, string>) };
  }
  if (state.pictured) state = { ...state, readouts: {} };
  if (id === "spring-mass") state = { ...state, damped: beat.kind === "limit" };
  if (id === "balloons-vsepr")
    state = {
      ...state,
      previousAction: continuous ? previous?.scene.action : undefined,
      ideal: state.ideal || /109[.,]5/.test(beat.say),
    };
  const symbols = Object.fromEntries(
    review.declaration.bindings
      .filter((b) => /^[\p{L}][\p{L}\p{N}_]{0,12}$/u.test(b.symbol))
      .map((b) => [b.param, b.symbol]),
  );
  return {
    id,
    state,
    scene,
    limit,
    symbols,
    say: beat.say,
    mistake: review.mistake,
    start:
      continuous && previous && previous.id === id
        ? spec.simulate(
            previous.state,
            previous.scene.action,
            (previous.scene.to ?? 1) * (spec.actions.find((a) => a.id === previous.scene.action)?.seconds ?? 3),
          )
        : spec.simulate(state, scene.action === "inflate" ? "inflate" : "", 0),

    yaw: beat.show.find((s) => s.yaw != null)?.yaw,
  };
}
