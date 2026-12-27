// Where each guide lives, for the pages, the sitemap and llms.txt.
import { getCollection, type CollectionEntry } from 'astro:content';
import { otherLocale, useDict, type Locale } from './i18n';

export type Guide = CollectionEntry<'guides'>;

/** The order of the groups in the list. */
export const guideGroups = ['exams', 'study', 'exercises', 'compare'] as const;

const slugOf = (guide: Guide) => guide.id.split('/')[1];

export async function guidesIn(locale: Locale): Promise<Guide[]> {
  const guides = await getCollection('guides', ({ id }) => id.startsWith(`${locale}/`));
  return guides.sort((a, b) => guideGroups.indexOf(a.data.group) - guideGroups.indexOf(b.data.group) || a.data.order - b.data.order);
}

export const guidePath = (locale: Locale, slug: string) => `${useDict(locale).routes.guides}${slug}/`;

/** This guide's address and, when it is translated, the address in the other language. */
export function guidePaths(locale: Locale, guide: Guide) {
  const { translation } = guide.data;
  return {
    path: guidePath(locale, slugOf(guide)),
    altPath: translation && guidePath(otherLocale(locale), translation),
  };
}

/** The other guides of the same group, starting with the one that follows. */
export async function relatedGuides(locale: Locale, guide: Guide, count = 4): Promise<Guide[]> {
  const group = (await guidesIn(locale)).filter((other) => other.data.group === guide.data.group);
  const at = group.findIndex((other) => other.id === guide.id);
  return [...group.slice(at + 1), ...group.slice(0, at)].slice(0, count);
}

export async function guideStaticPaths(locale: Locale) {
  return (await guidesIn(locale)).map((guide) => ({ params: { slug: slugOf(guide) }, props: { guide } }));
}
