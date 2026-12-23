import { lewisMolecule } from "./lewisMolecule";
import { GridMesh, type BuiltSolid, type GenericPiece, type V3 } from "./solidBuilder";
import type { PremadeFigure } from "./premadeFigure";

/** `geometry` is a key of the String Catalog, shown translated. */
const catalogue: Record<
  string,
  { geometry: string; angle: number; shape: "bent" | "pyramidal" | "tetrahedral" | "planar" | "linear" }
> = {
  H2O: { geometry: "Bent", angle: 104.5, shape: "bent" },
  NH3: { geometry: "Trigonal pyramidal", angle: 107, shape: "pyramidal" },
  CH4: { geometry: "Tetrahedral", angle: (Math.acos(-1 / 3) * 180) / Math.PI, shape: "tetrahedral" },
  CCl4: { geometry: "Tetrahedral", angle: (Math.acos(-1 / 3) * 180) / Math.PI, shape: "tetrahedral" },
  BF3: { geometry: "Trigonal planar", angle: 120, shape: "planar" },
  CO2: { geometry: "Linear", angle: 180, shape: "linear" },
};
export interface MoleculeSpec {
  formula: string;
  geometry: string;
  angle: number;
  shape: (typeof catalogue)[string]["shape"];
}
const formulaKey = (s: string) => s.replace(/[₀-₉]/g, (c) => String("₀₁₂₃₄₅₆₇₈₉".indexOf(c))).replace(/\s/g, "");
export function moleculeOf(scene: {
  premade?: { type: string; params: Record<string, unknown> } | null;
}): MoleculeSpec | null {
  const f = scene.premade;
  if (f?.type !== "molecule3d") return null;
  const raw = f.params.formula ?? f.params.molecule;
  if (typeof raw !== "string") return null;
  const formula = formulaKey(raw),
    entry = catalogue[formula];
  if (!entry || !lewisMolecule(formula)) return null;
  if (
    f.params.angle !== undefined &&
    (typeof f.params.angle !== "number" ||
      !Number.isFinite(f.params.angle) ||
      Math.abs(f.params.angle - entry.angle) > 1)
  )
    return null;
  return { formula, ...entry };
}
export function molecularAngle(a: V3, b: V3) {
  return (
    (Math.acos(
      Math.max(-1, Math.min(1, a.reduce((s, v, i) => s + v * b[i]!, 0) / (Math.hypot(...a) * Math.hypot(...b)))),
    ) *
      180) /
    Math.PI
  );
}
export function moleculePositions(spec: MoleculeSpec, angle = spec.angle): V3[] {
  const t = (angle * Math.PI) / 180;
  switch (spec.shape) {
    case "bent":
      return [
        [0, 0, 0],
        [-Math.sin(t / 2), -Math.cos(t / 2), 0],
        [Math.sin(t / 2), -Math.cos(t / 2), 0],
      ];
    case "linear":
      return [
        [0, 0, 0],
        [-1, 0, 0],
        [1, 0, 0],
      ];
    case "planar":
      return [
        [0, 0, 0],
        ...[0, 1, 2].map((i) => [Math.cos((i * 2 * Math.PI) / 3), Math.sin((i * 2 * Math.PI) / 3), 0] as V3),
      ];
    case "tetrahedral":
      return [
        [0, 0, 0],
        ...[
          [1, 1, 1],
          [1, -1, -1],
          [-1, 1, -1],
          [-1, -1, 1],
        ].map((p) => p.map((v) => v / Math.sqrt(3)) as V3),
      ];
    case "pyramidal": {
      const z = Math.sqrt(Math.max(0, (Math.cos(t) + 0.5) / 1.5)),
        r = Math.sqrt(1 - z * z);
      return [
        [0, 0, 0],
        ...[0, 1, 2].map((i) => [r * Math.cos((i * 2 * Math.PI) / 3), -z, r * Math.sin((i * 2 * Math.PI) / 3)] as V3),
      ];
    }
  }
}
const colors: Record<string, number> = {
  H: 0xf3f7ff,
  C: 0x667588,
  N: 0x339bff,
  O: 0xff6b6b,
  F: 0x68dca4,
  Cl: 0x68dca4,
  B: 0xf6bb88,
};
/**
 * The parts a lesson may name, by the ids `buildMolecule` gives them: each atom (the central one first, as the figure
 * builds it) and the arc of the bond angle. Bonds are left out: an atom or the angle is what a sentence points at.
 */
export function moleculeParts(spec: MoleculeSpec): { id: string; meaning: string }[] {
  const molecule = lewisMolecule(spec.formula);
  if (!molecule) return [];
  const degree = molecule.atoms.map((_, i) => molecule.bonds.filter((b) => b.a === i || b.b === i).length);
  const centre = degree.indexOf(Math.max(...degree));
  const atoms = molecule.atoms.map((atom, i) => ({
    id: `atom${i}`,
    meaning: i === centre ? `${atom.symbol}, the central atom` : atom.symbol,
  }));
  return [...atoms.slice(centre, centre + 1), ...atoms.filter((_, i) => i !== centre)].concat({
    id: "angle",
    meaning: `the arc of the ${Number(spec.angle.toFixed(1))}° bond angle`,
  });
}

export function buildMolecule(spec: MoleculeSpec, length = 1.5, angle = spec.angle): BuiltSolid {
  const molecule = lewisMolecule(spec.formula)!;
  const positions = moleculePositions(spec, angle).map((p) => p.map((v) => v * length) as V3);
  // Lewis drawings need not list the central atom first (CO2 lists O,C,O).
  const degree = molecule.atoms.map((_, i) => molecule.bonds.filter((b) => b.a === i || b.b === i).length);
  const centre = degree.indexOf(Math.max(...degree));
  const order = [centre, ...molecule.atoms.map((_, i) => i).filter((i) => i !== centre)];
  const atomPositions = molecule.atoms.map((_, i) => positions[order.indexOf(i)]!);
  const pieces: GenericPiece[] = [];
  const labels: { text: string; position: V3 }[] = [];
  molecule.atoms.forEach((atom, i) => {
    const p = atomPositions[i]!,
      r = atom.symbol === "H" ? 0.17 : 0.27;
    pieces.push({
      name: `atom${i}`,
      look: "atom",
      color: colors[atom.symbol],
      line: [],
      mesh: new GridMesh(13, 19, (u, v) => {
        const theta = (u * Math.PI) / 12,
          phi = (v * 2 * Math.PI) / 18;
        return [
          p[0] + r * Math.sin(theta) * Math.cos(phi),
          p[1] + r * Math.cos(theta),
          p[2] + r * Math.sin(theta) * Math.sin(phi),
        ];
      }),
    });
    labels.push({ text: atom.symbol, position: [p[0], p[1] + r + 0.15, p[2]] });
  });
  molecule.bonds.forEach((b) => {
    const a = atomPositions[b.a]!,
      end = atomPositions[b.b]!,
      axis = end.map((v, i) => v - a[i]!) as V3;
    const norm = Math.hypot(...axis),
      u = axis.map((v) => v / norm) as V3;
    const reference: V3 = Math.abs(u[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const cross = (a: V3, b: V3): V3 => [
      a[1] * b[2] - a[2] * b[1],
      a[2] * b[0] - a[0] * b[2],
      a[0] * b[1] - a[1] * b[0],
    ];
    const v0 = cross(u, reference),
      v = v0.map((x) => x / Math.hypot(...v0)) as V3,
      w = cross(u, v);
    for (let bond = 0; bond < b.order; bond++)
      pieces.push({
        name: `bond${b.a}-${b.b}-${bond}`,
        look: "atom",
        color: 0xc5d2e3,
        line: [],
        mesh: new GridMesh(2, 13, (i, j) => {
          const phi = (j * 2 * Math.PI) / 12;
          return a.map(
            (x, k) =>
              x +
              i * axis[k]! +
              (bond - (b.order - 1) / 2) * 0.13 * v[k]! +
              0.045 * (Math.cos(phi) * v[k]! + Math.sin(phi) * w[k]!),
          ) as V3;
        }),
      });
  });
  // Arc between the first two bonds, using the computed vectors (also handles a straight angle).
  const a = positions[1]!.map((v) => v / length) as V3,
    b = positions[2]!.map((v) => v / length) as V3,
    theta = (molecularAngle(a, b) * Math.PI) / 180;
  pieces.push({
    name: "angle",
    look: "accentLine",
    mesh: null,
    line: bondAngleArc(a, b),
  });
  labels.push({ text: `${Number(((theta * 180) / Math.PI).toFixed(1))}°`, position: [0, 0.65, 0] });
  return { pieces, axes: [], labels };
}
/** Sample the angle between two unit bond directions, including a straight bond. */
export function bondAngleArc(a: V3, b: V3): V3[] {
  const theta = (molecularAngle(a, b) * Math.PI) / 180;
  const tangent =
    Math.abs(Math.sin(theta)) > 1e-6
      ? (b.map((v, i) => (v - Math.cos(theta) * a[i]!) / Math.sin(theta)) as V3)
      : ([0, 1, 0] as V3);
  return Array.from({ length: 41 }, (_, i) => {
    const t = (theta * i) / 40;
    return a.map((v, k) => 0.55 * (v * Math.cos(t) + tangent[k]! * Math.sin(t))) as V3;
  });
}

export function moleculeAnswerAgrees(figure: PremadeFigure | null, answer: string): boolean | null {
  if (figure?.type !== "molecule3d") return null;
  const spec = moleculeOf({ premade: figure });
  if (!spec) return false;
  return citedAngleAgrees(answer, spec.angle);
}
export function citedAngleAgrees(answer: string, reference: number): boolean | null {
  const angles = [...answer.matchAll(/(\d+(?:[.,]\d+)?)\s*°/g)].map((m) => Number(m[1]!.replace(",", ".")));
  return angles.length ? angles.some((a) => Math.abs(a - reference) <= 1) : null;
}
