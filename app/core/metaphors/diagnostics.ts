import type { LessonRequest } from "../lesson/mascotLessonProvider";
import type { MascotLesson } from "../lesson/mascotLesson";
import { MascotLessonPrompt } from "../lesson/mascotLessonPrompt";
import type { BeatScene } from "./types";

export type LocalTrace = (entry: object) => void;
const renders = new WeakMap<BeatScene, LocalTrace>();

/** One event per displayed beat, even when voice ticks redraw or WebGL is recreated. */
export function drawn(scene: BeatScene, mode: string) {
  renders.get(scene)?.({ mode });
  renders.delete(scene);
}

export function traceLesson(
  write: LocalTrace,
  request: LessonRequest,
  model: string,
  lesson: MascotLesson,
  raw?: string,
) {
  const key = crypto.randomUUID();
  const reply = raw ? JSON.parse(raw) : null;
  const scenes = (beats: { scene?: unknown }[]) => beats.map((b) => b?.scene ?? null);
  const review = lesson.review;
  write({
    key,
    question: request.questionText,
    candidates: request.metaphors ?? [],
    version: MascotLessonPrompt.version,
    model,
    raw: reply ? { analogy: reply.analogy, scenes: scenes(Array.isArray(reply.beats) ? reply.beats : []) } : null,
    review,
    approved: scenes(lesson.beats),
  });
  lesson.beats.forEach(({ scene }, beat) => {
    if (scene) renders.set(scene, (detail) => write({ key, beat, drawn: scene, ...detail }));
  });
}
