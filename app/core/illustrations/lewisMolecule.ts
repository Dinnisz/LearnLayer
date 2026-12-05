// Shared molecular topology and Lewis layout, extracted from the existing chemistry figures.
export interface LewisAtom {
  symbol: string;
  /** Where the atom sits in the sketch, in bond lengths. */
  x: number;
  y: number;
  /** Lone pairs once every bond is drawn, and while the bonds are still all single. */
  finalPairs: number;
  skeletonPairs: number;
}

export interface LewisBond {
  a: number;
  b: number;
  order: number;
}

export const valenceElectrons: Record<string, number> = {
  H: 1,
  B: 3,
  C: 4,
  N: 5,
  O: 6,
  F: 7,
  P: 5,
  S: 6,
  Cl: 7,
  Br: 7,
  I: 7,
};

export class LewisMolecule {
  constructor(
    readonly formula: string,
    readonly namePT: string,
    readonly nameEN: string,
    readonly atoms: LewisAtom[],
    readonly bonds: LewisBond[],
  ) {}

  /** Electrons that must be placed: the valence electrons of all the atoms. */
  get valenceElectrons(): number {
    return this.atoms.reduce((sum, atom) => sum + (valenceElectrons[atom.symbol] ?? 0), 0);
  }
  /** The electrons drawn once every bond has its final order. */
  get drawnElectrons(): number {
    return (
      2 * this.bonds.reduce((sum, bond) => sum + bond.order, 0) +
      2 * this.atoms.reduce((sum, atom) => sum + atom.finalPairs, 0)
    );
  }
  /** The electrons drawn while every bond is still single. */
  get skeletonElectrons(): number {
    return 2 * this.bonds.length + 2 * this.atoms.reduce((sum, atom) => sum + atom.skeletonPairs, 0);
  }
  /** Electrons an atom has round it: its lone pairs, and every pair it shares. */
  electronsAround(index: number, final = true): number {
    const shared = this.bonds
      .filter((bond) => bond.a === index || bond.b === index)
      .reduce((sum, bond) => sum + (final ? bond.order : 1), 0);
    return 2 * (final ? this.atoms[index]!.finalPairs : this.atoms[index]!.skeletonPairs) + 2 * shared;
  }
  /** valence electrons − electrons the atom keeps (its lone pairs and one of every shared pair). */
  formalCharge(index: number): number {
    const shared = this.bonds
      .filter((bond) => bond.a === index || bond.b === index)
      .reduce((sum, bond) => sum + bond.order, 0);
    return (valenceElectrons[this.atoms[index]!.symbol] ?? 0) - 2 * this.atoms[index]!.finalPairs - shared;
  }
}

const atom = (symbol: string, x: number, y: number, final: number, skeleton?: number): LewisAtom => ({
  symbol,
  x,
  y,
  finalPairs: final,
  skeletonPairs: skeleton ?? final,
});
const bond = (a: number, b: number, order = 1): LewisBond => ({ a, b, order });

/**
 * Molecules a student draws by the octet rule. The lone pairs are those of the correct Lewis structure; the skeleton
 * column is what is left to place when every bond is single (it differs where a bond is multiple).
 */
export const lewisMolecules: LewisMolecule[] = (() => {
  const s = 0.79; // a 104.5° bend: sin 52.25°, cos 52.25°
  const c = 0.616;
  const m = (formula: string, pt: string, en: string, atoms: LewisAtom[], bonds: LewisBond[]) =>
    new LewisMolecule(formula, pt, en, atoms, bonds);
  return [
    m("H₂", "hidrogénio", "hydrogen", [atom("H", -0.5, 0, 0), atom("H", 0.5, 0, 0)], [bond(0, 1)]),
    m("F₂", "flúor", "fluorine", [atom("F", -0.6, 0, 3), atom("F", 0.6, 0, 3)], [bond(0, 1)]),
    m("Cl₂", "cloro", "chlorine", [atom("Cl", -0.6, 0, 3), atom("Cl", 0.6, 0, 3)], [bond(0, 1)]),
    m("O₂", "oxigénio", "oxygen", [atom("O", -0.6, 0, 2, 3), atom("O", 0.6, 0, 2, 2)], [bond(0, 1, 2)]),
    m("N₂", "azoto", "nitrogen", [atom("N", -0.6, 0, 1, 3), atom("N", 0.6, 0, 1, 1)], [bond(0, 1, 3)]),
    m("HF", "fluoreto de hidrogénio", "hydrogen fluoride", [atom("H", -0.8, 0, 0), atom("F", 0.8, 0, 3)], [bond(0, 1)]),
    m(
      "HCl",
      "cloreto de hidrogénio",
      "hydrogen chloride",
      [atom("H", -0.8, 0, 0), atom("Cl", 0.8, 0, 3)],
      [bond(0, 1)],
    ),
    m(
      "H₂O",
      "água",
      "water",
      [atom("O", 0, 0, 2), atom("H", -s, -c, 0), atom("H", s, -c, 0)],
      [bond(0, 1), bond(0, 2)],
    ),
    m(
      "H₂S",
      "sulfureto de hidrogénio",
      "hydrogen sulfide",
      [atom("S", 0, 0, 2), atom("H", -s, -c, 0), atom("H", s, -c, 0)],
      [bond(0, 1), bond(0, 2)],
    ),
    m(
      "NH₃",
      "amoníaco",
      "ammonia",
      [atom("N", 0, 0, 1), atom("H", -0.95, -0.3, 0), atom("H", 0.95, -0.3, 0), atom("H", 0, -1.0, 0)],
      [bond(0, 1), bond(0, 2), bond(0, 3)],
    ),
    m(
      "PH₃",
      "fosfina",
      "phosphine",
      [atom("P", 0, 0, 1), atom("H", -0.95, -0.3, 0), atom("H", 0.95, -0.3, 0), atom("H", 0, -1.0, 0)],
      [bond(0, 1), bond(0, 2), bond(0, 3)],
    ),
    m(
      "CH₄",
      "metano",
      "methane",
      [atom("C", 0, 0, 0), atom("H", -1, 0, 0), atom("H", 1, 0, 0), atom("H", 0, 1, 0), atom("H", 0, -1, 0)],
      [bond(0, 1), bond(0, 2), bond(0, 3), bond(0, 4)],
    ),
    m(
      "CCl₄",
      "tetraclorometano",
      "carbon tetrachloride",
      [
        atom("C", 0, 0, 0),
        atom("Cl", -0.8, 0.8, 3),
        atom("Cl", 0.8, 0.8, 3),
        atom("Cl", -0.8, -0.8, 3),
        atom("Cl", 0.8, -0.8, 3),
      ],
      [bond(0, 1), bond(0, 2), bond(0, 3), bond(0, 4)],
    ),
    m(
      "CO₂",
      "dióxido de carbono",
      "carbon dioxide",
      [atom("O", -1.2, 0, 2, 3), atom("C", 0, 0, 0), atom("O", 1.2, 0, 2, 3)],
      [bond(0, 1, 2), bond(1, 2, 2)],
    ),
    m(
      "HCN",
      "cianeto de hidrogénio",
      "hydrogen cyanide",
      [atom("H", -1.1, 0, 0), atom("C", 0, 0, 0), atom("N", 1.15, 0, 1, 3)],
      [bond(0, 1), bond(1, 2, 3)],
    ),
    m(
      "CH₂O",
      "metanal",
      "formaldehyde",
      [atom("C", 0, 0, 0), atom("O", 0, 1.15, 2, 3), atom("H", -0.95, -0.6, 0), atom("H", 0.95, -0.6, 0)],
      [bond(0, 1, 2), bond(0, 2), bond(0, 3)],
    ),
    m(
      "C₂H₄",
      "eteno",
      "ethene",
      [
        atom("C", -0.7, 0, 0, 1),
        atom("C", 0.7, 0, 0, 0),
        atom("H", -1.35, 0.9, 0),
        atom("H", -1.35, -0.9, 0),
        atom("H", 1.35, 0.9, 0),
        atom("H", 1.35, -0.9, 0),
      ],
      [bond(0, 1, 2), bond(0, 2), bond(0, 3), bond(1, 4), bond(1, 5)],
    ),
    m(
      "C₂H₂",
      "etino",
      "ethyne",
      [atom("H", -1.9, 0, 0), atom("C", -0.65, 0, 0, 1), atom("C", 0.65, 0, 0, 1), atom("H", 1.9, 0, 0)],
      [bond(0, 1), bond(1, 2, 3), bond(2, 3)],
    ),
    m(
      "BF₃",
      "trifluoreto de boro",
      "boron trifluoride",
      [atom("B", 0, 0, 0), atom("F", 0, 1.15, 3), atom("F", -1.0, -0.6, 3), atom("F", 1.0, -0.6, 3)],
      [bond(0, 1), bond(0, 2), bond(0, 3)],
    ),
  ];
})();

/** A formula as the model may write it ("H2O", "h2o", "H₂O") to the key used in the table. */
export function lewisMolecule(text: string): LewisMolecule | null {
  const key = (value: string) =>
    Array.from(value.replace(/ /g, ""))
      .map((ch) => {
        const code = ch.codePointAt(0)!;
        return code >= 0x2080 && code <= 0x2089 ? String(code - 0x2080) : ch;
      })
      .join("")
      .toLowerCase();
  const wanted = key(text);
  return lewisMolecules.find((molecule) => key(molecule.formula) === wanted) ?? null;
}

/** The directions (degrees) of the lone pairs of one atom: spread evenly over the widest gap between its bonds. */
export function lonePairAngles(index: number, pairs: number, molecule: LewisMolecule): number[] {
  if (pairs <= 0) return [];
  const here = molecule.atoms[index]!;
  const bonded: number[] = [];
  for (const b of molecule.bonds)
    if (b.a === index || b.b === index) {
      const other = molecule.atoms[b.a === index ? b.b : b.a]!;
      bonded.push((Math.atan2(other.y - here.y, other.x - here.x) * 180) / Math.PI);
    }
  const sorted = [...bonded].sort((a, b) => a - b);
  if (sorted.length === 0) return Array.from({ length: pairs }, (_, k) => (360 * k) / pairs);
  // The widest arc between neighbouring bonds, going round.
  let best = { start: sorted[0]!, gap: 0 };
  sorted.forEach((angle, offset) => {
    const next = offset + 1 < sorted.length ? sorted[offset + 1]! : sorted[0]! + 360;
    if (next - angle > best.gap) best = { start: angle, gap: next - angle };
  });
  const spacing = best.gap / (pairs + 1);
  return Array.from({ length: pairs }, (_, k) => best.start + spacing * (k + 1));
}

/** The angles of the pairs kept in the final structure: the skeleton's positions nearest to where the final pairs would go. */
export function finalPairIndices(index: number, molecule: LewisMolecule): number[] {
  const here = molecule.atoms[index]!;
  const skeleton = lonePairAngles(index, here.skeletonPairs, molecule);
  if (!(here.finalPairs < here.skeletonPairs)) return skeleton.map((_, i) => i);
  const wanted = lonePairAngles(index, here.finalPairs, molecule);
  const taken = new Set<number>();
  const gap = (angle: number, other: number) => {
    const d = Math.abs(angle - other) % 360;
    return Math.min(d, 360 - d);
  };
  for (const angle of wanted) {
    let nearest: number | null = null;
    for (let i = 0; i < skeleton.length; i++) {
      if (taken.has(i)) continue;
      if (nearest === null || gap(angle, skeleton[i]!) < gap(angle, skeleton[nearest]!)) nearest = i;
    }
    if (nearest !== null) taken.add(nearest);
  }
  return [...taken].sort((a, b) => a - b);
}

/** The octet circle round an atom (a duet for hydrogen), in world units; the lone pairs sit well inside it. */
export const lewisRingRadius = (symbol: string) => (symbol === "H" ? 0.5 : 0.8);
/** How far from its atom the two dots of a lone pair sit: clear of the symbol and of the circle. */
export const lewisPairDistance = 0.5;
