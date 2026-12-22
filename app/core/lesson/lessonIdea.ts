// An analogy asked aloud while the student is still working the exercise (no written solution on screen): the 3D scene
// tells the idea, and nothing of how this exercise is solved.

import type { LessonBeat, MascotLesson } from "./mascotLesson";

const quiet = (beat: LessonBeat): LessonBeat => ({
  ...beat,
  calc: null,
  // No line, option or figure is pointed at: only words of the statement the student is reading.
  show: beat.show.filter((mark) => mark.on === "statement" && mark.quote != null),
});

export const LessonIdea = {
  instruction: `

THE STUDENT IS STILL SOLVING THIS EXERCISE AND ASKED ONLY FOR THE ANALOGY. Reply with one opening beat and the five staged beats, nothing after them. Explain the idea behind the exercise with the scene. Never say a result, an intermediate value, the next step, the formula to use with its numbers, which option is right or what the answer is, not even in the limit beat or in "summary". When the scene ends in an outcome (what runs out, which side is bigger, where it stops), tell it of the scene's own things only and never say which of the exercise's things it is. Use only numbers written in the question.`,

  /**
   * The opening and the staged sentences alone, without a calculation, a mark on a step or the closing; no sentence at
   * all when the scene cannot play, so the voice answers.
   */
  kept(lesson: MascotLesson): MascotLesson {
    if (!lesson.review?.playable) return { ...lesson, beats: [], summary: null };
    const first = lesson.beats.findIndex((beat) => beat.scene);
    const beats = lesson.beats.filter(
      (beat, index) => beat.scene || beat.kind === "limit" || (index === 0 && index < first),
    );
    return { ...lesson, beats: beats.map(quiet), summary: null };
  },
};
