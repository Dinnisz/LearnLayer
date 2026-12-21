import type { BeatScene } from "./types";
// action/part/from/to, in speaking order. A break is part of the score, not
// interchangeable with a different warning from the same catalogue entry.
const scripts: Record<string, string> = {
  "zoom-lens-tangent": "bound-3 zoom/lens/0/.13 zoom/curve/.13/.4 zoom/line/.4/.87 secant/curve/0/.35 zoom/line/.87/1",
  "speedometer-odometer":
    "bound-1 drive/dial/0/.1 drive/road/.1/.36 drive/length/.36/.84 drive/dial/.84/.92 drive/length/.92/1",
  "car-prediction-taylor":
    "bound-1 predict/car/0/.12 predict/arrow/.12/.34 predict/track/.34/.72 predict/track/.72/.9 predict/arrow/.9/1",
};
export function score(id: string) {
  const row = scripts[id];
  if (!row) return;
  const [boundary, ...entries] = row.split(" ");
  return {
    boundary,
    row,
    shots: entries.map((entry): BeatScene => {
      const [action, part, from, to] = entry.split("/");
      return { action, part, from: +from, to: +to, set: [] };
    }),
  };
}
