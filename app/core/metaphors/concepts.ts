import { MetaphorCatalog } from "./catalog";
export const concepts = new Map<string, Set<string>>();
for (const spec of MetaphorCatalog.all())
  for (const key of spec.concepts) {
    const matches = concepts.get(key) ?? new Set<string>();
    matches.add(spec.id);
    concepts.set(key, matches);
  }
export const excludedConcepts = new Set([
  "pure-algebra",
  "poem-interpretation",
  "direct-translation",
  "mineral-classification",
  "simple-chronology",
  "vocabulary",
  "document-analysis",
]);
for (const id of excludedConcepts) concepts.set(id, new Set());
