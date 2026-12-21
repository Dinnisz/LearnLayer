import { it, expect } from "vitest";
import { readdirSync, readFileSync } from "node:fs";
import { MetaphorSelector } from "./selection";
import { MetaphorCatalog } from "./catalog";
import { validate } from "./metaphorLesson";
import { moment, type Moment } from "./metaphorScript";
import { MascotLessons } from "../lesson/mascotLesson";
import { guide } from "./guides";
import { candidateBlock } from "./metaphorPrompt";
import { score } from "./score";

it("gives every action a timed guide ending at its settled pose", () => {
  for (const scene of MetaphorCatalog.all())
    for (const action of scene.actions) expect(guide(scene, action), scene.id + "." + action.id).toContain("100%");
});
const dir = "core/metaphors/fixtures/scores/";
for (const file of readdirSync(dir))
  it("plays and verifies the entire score for " + file, () => {
    const raw = JSON.parse(readFileSync(dir + file, "utf8"));
    const ctx = {
      ...raw.ctx,
      language: "pt",
      metaphors: MetaphorSelector.candidates({ question: raw.ctx.questionText, work: raw.ctx.work }),
    };
    const lesson = MascotLessons.decode(JSON.stringify({ ...raw, summary: null }));
    const out = validate(ctx, lesson);
    const spec = MetaphorCatalog.byId(raw.analogy.id)!;
    expect(candidateBlock(spec.id)).toContain(score(spec.id)!.row);
    expect(out.review?.playable, JSON.stringify(out.review)).toBe(true);
    let prev: Moment | null = null;
    for (const [i, b] of out.beats.entries()) {
      const m: Moment = moment(out.review, b, prev)!;
      expect(m.scene.shot).toBe(i);
      if (prev) {
        const act = spec.actions.find((a) => a.id === prev!.scene.action)!;
        expect(m.start).toEqual(spec.simulate(prev.state, act.id, act.seconds * prev.scene.to!));
      }
      prev = m;
    }
    expect(validate(ctx, { ...lesson, beats: lesson.beats.slice(0, 2) }).review?.playable).toBe(false);
    const invalid = structuredClone(lesson);
    invalid.beats[2].scene!.to = invalid.beats[2].scene!.from;
    expect(validate(ctx, invalid).review?.playable).toBe(false);
  });
