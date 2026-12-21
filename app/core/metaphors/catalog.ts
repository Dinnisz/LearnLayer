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
// The files group each scene's strings under its id («balance-scale»: {«title», «bag.thing»…}); the keys are
// «metaphor.<id>.<key>».
for (const [lang, scenes] of [
  ["en", en],
  ["pt-PT", pt],
] as const) {
  const target = additions[lang];
  for (const [id, strings] of Object.entries(scenes as Record<string, Record<string, string>>))
    for (const [rest, value] of Object.entries(strings)) {
      const key = "metaphor." + id + "." + rest;
      target[key] = value;
      if (key.endsWith(".card")) target[key.slice(0, -4) + "spoken"] ??= value;
    }
}
// The English glosses and limits are already part of the model's catalogue.
// Keep only translation overrides in the locale bundle.
for (const s of entries) {
  // An English title is the first thing the scene holds, and a piece is named by its id («eggs» → «Eggs»), unless
  // metaphors.en.json says otherwise.
  additions.en[s.titleKey] ??= s.holds[0];
  for (const p of s.parts) {
    additions.en[p.labelKey] ??= p.id[0].toUpperCase() + p.id.slice(1);
    additions.en[p.labelKey.replace(/thing$/, "concept")] ??= p.standsFor;
  }
  for (const b of s.breaks) {
    const card = (additions.en[b.cardKey] ??= b.text);
    additions.en[b.cardKey.replace(/card$/, "spoken")] ??= card;
  }
}
registry.install(entries, structure);
export const MetaphorCatalog = {
  version: registry.version,
  byId: registry.byId,
  all: (): readonly MetaphorSpec[] => entries,
};
