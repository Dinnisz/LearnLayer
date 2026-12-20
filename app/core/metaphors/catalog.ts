import type { MetaphorSpec } from "./types";
const entries: MetaphorSpec[] = [];
const byId = new Map(entries.map((s) => [s.id, s]));
export const MetaphorCatalog = {
  version: 1,
  all: (): readonly MetaphorSpec[] => entries,
  byId: (id: string) => byId.get(id),
};
