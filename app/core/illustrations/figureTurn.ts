// A Windows addition (not in the Mac app), 2026-11-27: the one thing the student may do to a figure is turn a figure
// of space (Dinis: "isso podes deixar para o usuário poder rodar"). Sliders, points and buttons stay the mascot's; a
// projected 3D figure (Stokes, Gauss, a field of space, a surface with its flux, cylindrical or spherical coordinates)
// carries its turn as a `view` parameter in degrees, which a drag across the picture sets.

import type { IllustrationParameter } from "./illustration";

/** Half a degree per pixel dragged; right turns the figure the way the finger goes. */
const degreesPerPixel = 0.5;

/** Whether the student may turn this figure now: it has a turn, and no lesson beat holds one. */
export function turnable(
  parameters: readonly IllustrationParameter[] | null | undefined,
  lesson: Readonly<Record<string, number>> | null,
): boolean {
  return (parameters ?? []).some((parameter) => parameter.name === "view") && lesson?.view === undefined;
}

/** The turn after dragging `dx` pixels from a turn of `start` degrees, whole degrees within −180 … 180. */
export function draggedView(start: number, dx: number): number {
  return Math.round(Math.max(-180, Math.min(180, start - dx * degreesPerPixel))) + 0;
}

/** The values the figure is compiled with: the student's turn, then whatever the lesson's beat sets (the beat wins);
 * null when neither changes anything, so the exercise's own figure is drawn. */
export function figureValues(
  studentView: number | null,
  lesson: Readonly<Record<string, number>> | null,
): Record<string, number> | null {
  if (studentView === null && !lesson) return null;
  return { ...(studentView === null ? {} : { view: studentView }), ...lesson };
}
