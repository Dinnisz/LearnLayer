import type { BeatScene } from "./types";
// action/part/from/to, in speaking order. A break is part of the score, not
// interchangeable with a different warning from the same catalogue entry.
const scripts: Record<string, string> = {
  "zoom-lens-tangent": "bound-3 zoom/lens/0/.13 zoom/curve/.13/.4 zoom/line/.4/.87 secant/curve/0/.35 zoom/line/.87/1",
  "speedometer-odometer":
    "bound-1 drive/dial/0/.1 drive/road/.1/.36 drive/length/.36/.84 drive/dial/.84/.92 drive/length/.92/1",
  "car-prediction-taylor":
    "bound-1 predict/car/0/.12 predict/arrow/.12/.34 predict/track/.34/.72 predict/track/.72/.9 predict/arrow/.9/1",
  "bucket-rate":
    "no-negative-level fill/tap/0/.12 fill/drain/.12/.34 fill/bucket/.34/.72 fill/levelMark/.72/.86 fill/bucket/.86/1",
  "water-circuit":
    "cut-wire open/pump/0/.28 open/narrow1/.28/.73 addParallel/narrow2/.3/1 cutPipe/pipe/0/1 toCircuit/flowMeter/0/1",
  "balloons-vsepr":
    "contact-vs-charge inflate/knot/0/.32 inflate/balloon1/.32/.84 addLonePair/loneBalloon1/0/1 showAngle/angleArc/0/1 morphToMolecule/molecule/0/1",
  "balance-scale":
    "bound-2 balance/scale/0/.38 balance/bag/.38/1 subtract/weights/0/.73 subtract/scale/.73/1 toEquation/bag/0/1",
  "spring-mass":
    "bound-1 release/mass/0/.16 release/coil/.16/.64 heavier/mass/0/1 release/coil/.32/.8 release/bench/.8/1",
  "market-stalls":
    "bound-1 adjust/stall/0/.22 adjust/buyers/.22/.52 adjust/stall/.52/1 demand/buyers/0/1 adjust/stall/.7/1",
  "ice-skaters-push": "bound-1 push/left/0/.14 push/right/.14/.34 push/left/.34/.67 push/ice/.67/.82 push/right/.82/1",
  "energy-stairs":
    "no-climbing emit/energyAxis/0/.12 emit/electron/.12/.36 emit/photon/.36/.69 emit/energyAxis/.69/.84 emit/photon/.84/1",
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
