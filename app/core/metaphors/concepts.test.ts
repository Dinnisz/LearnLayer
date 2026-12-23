import { it, expect } from "vitest";
import { concepts, excludedConcepts } from "./concepts";
import { MetaphorCatalog } from "./catalog";
it("keeps concepts linked or explicitly excluded", () => {
  for (const [name, ids] of concepts) {
    expect(ids.size || excludedConcepts.has(name)).toBeTruthy();
    for (const id of ids) expect(MetaphorCatalog.byId(id)?.concepts).toContain(name);
  }
  for (const id of excludedConcepts) expect(concepts.get(id)?.size).toBe(0);
});
