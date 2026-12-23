import { it, expect } from "vitest";
import { readFileSync } from "node:fs";
import { translatorFor } from "../i18n";
import { MetaphorCatalog } from "./catalog";
import { launched } from "./integrated";
import { mentions, namesOf } from "./narration";
import { covers, pointed } from "./pointer";
import { score } from "./score";
import { initial } from "./spec";

const t = translatorFor("pt-PT", "windows");
for (const id of launched)
  it(id + ": every sentence turns blue a piece that is on screen, and names it", () => {
    const spec = MetaphorCatalog.byId(id)!;
    const raw = JSON.parse(readFileSync("core/metaphors/fixtures/scores/" + id + ".json", "utf8"));
    const state = initial(spec, raw.analogy.variant ?? spec.variants[0]);
    const pieces = spec.build(state).parts.map((p) => p.id);
    score(id, state.variant)!.shots.forEach((shot, i) => {
      const only = pointed(id, shot.part, i, state) ?? [shot.part!];
      for (const one of only)
        expect(
          pieces.some((p) => covers([one], p)),
          id + " has " + one,
        ).toBe(true);
      const seconds = spec.actions.find((a) => a.id === shot.action)!.seconds;
      // A piece's pose is its own, or that of the object it belongs to.
      const presence = (piece: string, u: number) => {
        const { parts } = spec.simulate(state, shot.action, u * seconds);
        const chain = piece.split(".").map((_, n, all) => all.slice(0, all.length - n).join("."));
        const cue = chain.find((c) => c.split(".").at(-1)!.startsWith("cue"));
        if (cue) return parts[cue]?.presence ?? 0;
        return parts[chain.find((c) => parts[c]) ?? ""]?.presence ?? 1;
      };
      const visible = pieces.filter((p) => covers(only, p) && presence(p, shot.to!) > 0.3);
      expect(visible, id + " sentence " + (i + 1)).not.toEqual([]);
      // The fourth sentence is about the limit of the comparison: it may name no piece.
      const say: string = raw.beats[i].say;
      if (i !== 3) expect(mentions(say, namesOf(spec, shot.part, t as never)), id + ": " + say).not.toEqual([]);
    });
  });
it("follows the sentence: the next domino, then the last; the bar of k", () => {
  const dominoes = MetaphorCatalog.byId("dominoes-induction")!;
  const s = initial(dominoes);
  expect(pointed("dominoes-induction", "row", 1, s)).toEqual(["row.1"]);
  expect(pointed("dominoes-induction", "row", 2, s)).toBeNull();
  // A part the score does not expect at that sentence keeps its whole colour.
  expect(pointed("dominoes-induction", "row", 0, s)).toBeNull();
  const board = MetaphorCatalog.byId("galton-board")!;
  expect(pointed("galton-board", "bins", 4, initial(board, "standard", { k: 2 }))).toEqual(["bins.2"]);
  expect(covers(["=deck"], "deck.3")).toBe(false);
  expect(covers(["row.1"], "row.10")).toBe(false);
});
