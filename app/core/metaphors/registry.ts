import type { MetaphorSpec } from "./types";
import type { structure } from "./structural";
// A lesson without candidates never needs the scene builders. Selection installs the
// catalogue before the request, so streaming and cached responses use the same ids.
const byId = new Map<string, MetaphorSpec>();
export const registry = {
  version: 6,
  byId: (id: string) => byId.get(id),
  checkStructure: undefined as typeof structure | undefined,
  install(entries: MetaphorSpec[], check: typeof structure) {
    byId.clear();
    for (const s of entries) byId.set(s.id, s);
    this.checkStructure = check;
  },
};
