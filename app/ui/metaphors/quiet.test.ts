import { it, expect } from "vitest";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { initial } from "@core/metaphors/spec";
import { quiet, shownRows, shownBadge } from "./quiet";

it("keeps the analogy scenes quiet: no labels, leader lines, panel, ghost or orbit", () => {
  expect(quiet).toEqual({ labels: false, thread: false, board: false, badges: false, ghost: false, orbit: false });
});
const integrated = Object.values(
  import.meta.glob<{ analogy: { id: string } }>("../../core/metaphors/fixtures/scores/*.json", {
    eager: true,
    import: "default",
  }),
).map((f) => f.analogy.id);
const sample = MetaphorCatalog.all()
  .map((s) => s.id)
  .filter((id, i) => !integrated.includes(id) && i % 6 === 0);
for (const id of [...integrated, ...sample])
  it(id + " shows no label over or beside its pieces at any moment", () => {
    const spec = MetaphorCatalog.byId(id)!;
    const state = initial(spec, spec.variants[0]!);
    expect(shownRows(spec.parts)).toHaveLength(0);
    for (const action of spec.actions)
      for (const u of [0, 0.25, 0.5, 0.75, 1]) {
        const frame = spec.simulate(state, action.id, action.seconds * u);
        const badges = Object.entries(frame.parts).filter(
          ([part, pose]) => pose.label && (pose.presence ?? 1) > 0 && shownBadge(part, id),
        );
        // The odometer's counter is the object itself, not a label.
        for (const [part] of badges) expect([id, part]).toEqual(["speedometer-odometer", "length"]);
      }
  });
