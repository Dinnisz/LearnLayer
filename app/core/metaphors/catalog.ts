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
import { registry } from "./registry";
import { structure } from "./structural";
import { additions } from "../i18n";
import en from "../i18n/windows/metaphors.en.json";
import pt from "../i18n/windows/metaphors.pt-PT.json";
for (const [lang, strings] of [
  ["en", en],
  ["pt-PT", pt],
] as const) {
  const target = additions[lang];
  Object.assign(target, strings);
  for (const [key, value] of Object.entries(strings))
    if (key.endsWith(".card")) target[key.slice(0, -4) + "spoken"] ??= value;
}
registry.install(entries, structure);
export const MetaphorCatalog = {
  version: registry.version,
  byId: registry.byId,
  all: (): readonly MetaphorSpec[] => entries,
};
