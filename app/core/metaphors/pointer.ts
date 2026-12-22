import type { MetaphorState } from "./types";
import { score } from "./score";
/**
 * Which pieces of the part in focus turn blue. By default the whole part does. A scene listed here narrows that to the
 * piece its sentence is about (the next domino, the middle bar, the water rather than the glass), so the blue piece is
 * always the one being named. A key is «part» for every sentence, or «shot/part» for one of the five.
 *
 * A name covers its pieces too («dial.needle»); «=deck» is that piece alone.
 */
type Pieces = readonly string[] | ((state: MetaphorState) => readonly string[]);
const pointers: Record<string, Record<string, Pieces>> = {
  "bucket-rate": { bucket: ["bucket.liquid", "bucket.drops"] },
  "trophic-relay-energy": {
    producer: ["producer.level", "producer.base"],
    primary: [
      "primary.level",
      "primary.base",
      "primary.cueDrop0",
      "primary.cueDrop1",
      "primary.cueDrop2",
      "primary.cueDrop3",
    ],
    secondary: [
      "secondary.level",
      "secondary.base",
      "secondary.cueDrop0",
      "secondary.cueDrop1",
      "secondary.cueDrop2",
      "secondary.cueDrop3",
    ],
  },
  "speedometer-odometer": { dial: ["dial.needle", "dial.pivot"], length: ["=length"] },
  "two-balls-drop": { moving: ["=moving"] },
  "dominoes-induction": { "1/row": ["row.1"], "3/row": ["row.6"], "4/row": ["row.6"] },
  // The smallest doll is a body and a head.
  "russian-dolls-recursion": { core: ["core", "dolls.4"], dolls: ["dolls", "core"] },
  "house-argumentative-text": { walls: ["walls"] },
  "river-causes-history": { "0/tributary": ["tributary.0"], "1/tributary": ["tributary.1"] },
  // The beam and the pans: what is level when both sides are equal.
  "balance-scale": { scale: ["scale.2", "scale.5", "scale.6"] },
  "bridge-argument": { deck: ["=deck"] },
  "galton-board": { "4/bins": (s) => ["bins." + s.values.k] },
};
/** The pieces to turn blue for `part` at `shot`, or null when the whole part does. */
export function pointed(
  id: string,
  part: string | null | undefined,
  shot: number | undefined,
  state: MetaphorState,
): readonly string[] | null {
  const own = part ? pointers[id] : undefined;
  if (!own) return null;
  // A sentence's own choice holds only for the part the score expects there.
  const exact =
    shot != null && score(id, state.variant)?.shots[shot]?.part === part ? own[shot + "/" + part] : undefined;
  const pieces = exact ?? own[part!];
  return !pieces ? null : typeof pieces === "function" ? pieces(state) : pieces;
}
/** Whether piece `id` is one of `pieces` («=deck» matches that piece alone). */
export const covers = (pieces: readonly string[], id: string) =>
  pieces.some((p) => (p[0] === "=" ? id === p.slice(1) : id === p || id.startsWith(p + ".")));
