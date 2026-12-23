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
  /** A dotted curve of at least this many beads, packed closer than ~2.6 radii, draws every other bead. */
  thinRows: 14,
  /** Scenes whose dotted rows draw a continuous curve. Rows that count something (bacteria, eggs, coins) never thin. */
  curves: ["car-prediction-taylor", "zoom-lens-tangent", "graph-sheet-moves"] as readonly string[],
  /** Scenes whose pieces are known by a letter or number written on them (the queue's A, B and C, a DNA base, a page
   * number): that mark is part of the object, like the odometer's counter, and stays on it. */
  tags: [
    "restaurant-queue",
    "train-cars-linked-list",
    "zipper-dna",
    "card-decks-meiosis",
    "newspaper-pile-strata",
    "recipe-photocopy-protein",
    "phone-book-binary",
    "lockers-hash",
  ] as readonly string[],
  /** A ring round the piece being talked about. Off: the piece turning blue is the only pointer (Dinis, 2026-12-21:
   * «é sempre melhor evidenciar trocando a cor para azul», never both). */
  ring: false,
  /** At the sentence where the analogy stops working, the ring round the piece turns dashed (only with `ring`). */
  limitSign: false,
};
/** The beads a dense dotted curve drops: every odd one, always keeping the first and the last. Rows whose count
 * means something (a dozen eggs, coins, lockers) are spaced out and stay whole. */
export function thinned(
  specId: string,
  parts: readonly {
    id: string;
    position: readonly number[];
    primitive: { kind: string; radius?: number };
    look?: string;
  }[],
): Set<string> {
  const out = new Set<string>();
  if (!quiet.thinRows || !quiet.curves.includes(specId)) return out;
  const rows = new Map<string, { id: string; n: number; at: readonly number[]; r: number }[]>();
  for (const p of parts) {
    const m = /^(.*?)(\d+)$/.exec(p.id);
    if (!m || p.primitive.kind !== "sphere" || p.look !== "detail") continue;
    rows.set(m[1], [
      ...(rows.get(m[1]) ?? []),
      { id: p.id, n: Number(m[2]), at: p.position, r: p.primitive.radius ?? 0 },
    ]);
  }
  for (const row of rows.values()) {
    if (row.length < quiet.thinRows) continue;
    row.sort((a, b) => a.n - b.n);
    const gaps = row.slice(1).map((b, i) => Math.hypot(...b.at.map((v, k) => v - row[i].at[k])));
    const gap = [...gaps].sort((a, b) => a - b)[gaps.length >> 1];
    if (!(gap < 2.6 * row[0].r)) continue;
    const last = row[row.length - 1].n;
    for (const r of row) if (r.n % 2 === 1 && r.n !== last) out.add(r.id);
  }
  return out;
}
/** The in-scene label rows the canvas draws for a scene's mapping. */
export function shownRows<T extends { id: string }>(rows: readonly T[]): readonly T[] {
  return quiet.labels ? rows : [];
}
/** Whether a pose label is drawn over a piece. */
export function shownBadge(id: string, specId: string) {
  return quiet.badges || (specId === "speedometer-odometer" && id === "length") || quiet.tags.includes(specId);
}
