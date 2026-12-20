import type { MetaphorSpec } from "./types";
import { biology } from "./specs/biology";
import { calculus } from "./specs/calculus";
import { chemistry } from "./specs/chemistry";
import { computing } from "./specs/computing";
import { economics } from "./specs/economics";
import { geology } from "./specs/geology";
import { logic } from "./specs/logic";
import { math } from "./specs/math";
import { physics } from "./specs/physics";
import { text } from "./specs/text";
const entries: MetaphorSpec[] = [
  ...biology,
  ...calculus,
  ...chemistry,
  ...computing,
  ...economics,
  ...geology,
  ...logic,
  ...math,
  ...physics,
  ...text,
];
const byId = new Map(entries.map((s) => [s.id, s]));
export const MetaphorCatalog = {
  version: 5,
  all: (): readonly MetaphorSpec[] => entries,
  byId: (id: string) => byId.get(id),
};
