import { integrated as offered } from "@core/metaphors/integrated";
import { it, expect } from "vitest";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { initial } from "@core/metaphors/spec";
import { Color, Mesh, InstancedMesh, MeshBasicMaterial, MeshPhysicalMaterial } from "three";
import { SYSTEM_BLUE_DARK } from "../styles/accent";
import { objects } from "./sceneObjects";
import { quiet, shownRows, shownBadge, thinned } from "./quiet";

it("keeps the analogy scenes quiet: no labels, leader lines, panel, ghost or orbit", () => {
  expect(quiet).toEqual({
    labels: false,
    thread: false,
    board: false,
    badges: false,
    ghost: false,
    orbit: false,
    blueOnlyOnFocus: true,
    thinRows: 14,
    curves: ["car-prediction-taylor", "zoom-lens-tangent", "graph-sheet-moves"],
    tags: [
      "restaurant-queue",
      "train-cars-linked-list",
      "zipper-dna",
      "card-decks-meiosis",
      "newspaper-pile-strata",
      "recipe-photocopy-protein",
      "phone-book-binary",
      "lockers-hash",
    ],
    ring: false,
    limitSign: false,
  });
});
const integrated = Object.values(
  import.meta.glob<{ analogy: { id: string } }>("../../core/metaphors/fixtures/scores/*.json", {
    eager: true,
    import: "default",
  }),
).map((f) => f.analogy.id);
for (const id of offered) expect(integrated).toContain(id);
for (const id of MetaphorCatalog.all().map((s) => s.id))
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
        for (const [part] of badges)
          if (!quiet.tags.includes(id)) expect([id, part]).toEqual(["speedometer-odometer", "length"]);
      }
  });

const blue = new Color(SYSTEM_BLUE_DARK);
for (const spec of MetaphorCatalog.all())
  it(spec.id + " keeps full blue on the focused piece only", () => {
    for (const variant of spec.variants) {
      const scene = spec.build(initial(spec, variant));
      for (const focus of [null, ...spec.parts.map((p) => p.id)]) {
        const { group, dispose } = objects(scene, false, focus);
        const strong = new Set<string>();
        group.traverse((m) => {
          if (!(m instanceof Mesh)) return;
          const mat = m.material as MeshBasicMaterial | MeshPhysicalMaterial;
          const full = (c: Color) => c.equals(blue);
          const lit =
            m instanceof InstancedMesh && m.instanceColor
              ? Array.from({ length: m.count }, (_, i) => m.getColorAt(i, new Color())).some(full)
              : full(mat.color);
          if (lit && m.visible !== false) strong.add(m.name);
        });
        dispose();
        const within = (id: string) => !!focus && (id === focus || id.startsWith(focus + "."));
        expect([variant, focus, [...strong].filter((id) => !within(id))]).toEqual([variant, focus, []]);
      }
    }
  });

it("thins only the dotted curves, never a row that counts", () => {
  const spec = MetaphorCatalog.byId("car-prediction-taylor")!;
  const parts = spec.build(initial(spec, spec.variants[0])).parts;
  const dropped = thinned(spec.id, parts);
  expect(dropped.size).toBeGreaterThan(0);
  expect([...dropped].every((id) => /\d$/.test(id) && !id.endsWith("0"))).toBe(true);
  const jar = MetaphorCatalog.byId("doubling-jar")!;
  expect(thinned(jar.id, jar.build(initial(jar, jar.variants[0])).parts).size).toBe(0);
});

it("keeps only the short marks that name a piece on tagged scenes, never a reading with units", () => {
  for (const id of quiet.tags) {
    const spec = MetaphorCatalog.byId(id)!;
    for (const variant of spec.variants) {
      const state = initial(spec, variant);
      for (const action of spec.actions)
        for (const u of [0, 0.5, 1])
          for (const pose of Object.values(spec.simulate(state, action.id, action.seconds * u).parts))
            if (pose.label) expect(pose.label, id).toMatch(/^[\p{L}\d]{1,3}$/u);
    }
  }
});
