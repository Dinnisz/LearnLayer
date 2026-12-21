/**
 * The analogy scenes' quiet style, one place for every scene: on screen only the figure, the one blue piece being
 * talked about and the sentence being said (with the result at the end of it on the closing step). Everything that
 * competed with them — part labels, leader lines, the line from the word to the piece, side panel with formulas,
 * floating badges, flying numbers, the ghost of the previous pose, camera orbit — is off. The screen reader still
 * gets the full mapping through the figure's aria-label.
 */
export const quiet = {
  /** Labels beside the pieces and their leader lines. */
  labels: false,
  /** The thin line from the spoken word to the ring round its piece. */
  thread: false,
  /** The side panel with the mapping, the formulas and the graph. */
  board: false,
  /** Badges floating over pieces; a readout that is part of the object (the odometer's counter) stays. */
  badges: false,
  /** The faint copy of the previous pose. */
  ghost: false,
  /** Camera orbit and settle turns; a gentle dolly per sentence stays. */
  orbit: false,
  /** Blue only on the piece being talked about: with no piece in focus, every blue part rests in its pale tint. */
  blueOnlyOnFocus: true,
};
/** The in-scene label rows the canvas draws for a scene's mapping. */
export function shownRows<T extends { id: string }>(rows: readonly T[]): readonly T[] {
  return quiet.labels ? rows : [];
}
/** Whether a pose label is drawn over a piece. */
export function shownBadge(id: string, specId: string) {
  return quiet.badges || (specId === "speedometer-odometer" && id === "length");
}
