import type { MetaphorSpec } from "./types";
import { calculus } from "./specs/calculus";
import { chemistry } from "./specs/chemistry";
import { computing } from "./specs/computing";
import { math } from "./specs/math";
import { physics } from "./specs/physics";
const entries: MetaphorSpec[] = [...calculus, ...chemistry, ...computing, ...math, ...physics];
const byId = new Map(entries.map((s) => [s.id, s]));
export const MetaphorCatalog = {
  version: 3,
  all: (): readonly MetaphorSpec[] => entries,
  byId: (id: string) => byId.get(id),
};
