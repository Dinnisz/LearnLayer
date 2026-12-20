import type { MetaphorSpec } from "./types";
import { computing } from "./specs/computing";
import { math } from "./specs/math";
import { physics } from "./specs/physics";
const entries: MetaphorSpec[] = [...computing, ...math, ...physics];
const byId = new Map(entries.map((s) => [s.id, s]));
export const MetaphorCatalog = {
  version: 1,
  all: (): readonly MetaphorSpec[] => entries,
  byId: (id: string) => byId.get(id),
};
