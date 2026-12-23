import { expect, it } from "vitest";
import { additions as catalog } from "../i18n";
import { MetaphorCatalog } from "./catalog";
import { concepts } from "./concepts";
const entries = MetaphorCatalog.all();
it("indexes unique ids", () => expect(new Set(entries.map((s) => s.id)).size).toBe(entries.length));
for (const s of entries)
  it(s.id, () => {
    expect(s.breaks.length).toBeGreaterThanOrEqual(2);
    for (const b of s.breaks) {
      expect(b.text.trim().split(/\s+/).length).toBeGreaterThan(1);
      if (b.visual) expect(s.actions.map((a) => a.id)).toContain(b.visual);
      for (const lang of Object.values(catalog)) {
        const card = lang[b.cardKey];
        if (typeof card !== "string") throw new Error(b.cardKey);
        expect(card.split("(").length).toBe(card.split(")").length);
      }
    }
    for (const lang of Object.values(catalog))
      for (const key of [
        s.titleKey,
        ...s.parts.map((p) => p.labelKey),
        ...s.breaks.flatMap((b) => [b.cardKey, b.cardKey.replace(/card$/, "spoken")]),
        ...s.mapping.flatMap((m) => [m.thingKey, m.conceptKey]),
      ])
        expect(lang[key], key).toBeTruthy();
    for (const p of Object.values(s.params)) expect(p.default >= p.domain[0] && p.default <= p.domain[1]).toBe(true);
    for (const a of s.actions) for (const k of a.sets) expect(s.params[k]).toBeDefined();
    for (const key of s.concepts) expect(concepts.get(key)?.has(s.id)).toBe(true);
    expect(
      [
        ...s.holds,
        ...s.neverFor,
        ...s.parts.map((p) => p.standsFor),
        ...s.breaks.map((b) => b.text),
        ...s.actions.map((a) => a.shows),
      ].join(" "),
    ).not.toMatch(/[ãõç]|\b(uma|quando|entre|para)\b/i);
  });
