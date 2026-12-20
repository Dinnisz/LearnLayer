import type { MetaphorSpec } from "./types";
import { calculus } from "./specs/calculus";
import { chemistry } from "./specs/chemistry";
import { computing } from "./specs/computing";
import { economics } from "./specs/economics";
import { logic } from "./specs/logic";
import { math } from "./specs/math";
import { physics } from "./specs/physics";
const entries: MetaphorSpec[] = [...calculus, ...chemistry, ...computing, ...economics, ...logic, ...math, ...physics];
const byId = new Map(entries.map((s) => [s.id, s]));
export const MetaphorCatalog = {
  version: 4,
  all: (): readonly MetaphorSpec[] => entries,
  byId: (id: string) => byId.get(id),
};
