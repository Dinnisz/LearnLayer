// Where each guide lives, for the pages, the sitemap and llms.txt.
import { getCollection, type CollectionEntry } from 'astro:content';
import { otherLocale, useDict, type Locale } from './i18n';

export type Guide = CollectionEntry<'guides'>;

const slugOf = (guide: Guide) => guide.id.split('/')[1];

export async function guidesIn(locale: Locale): Promise<Guide[]> {
  const guides = await getCollection('guides', ({ id }) => id.startsWith(`${locale}/`));
  return guides.sort((a, b) => a.data.order - b.data.order);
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

export async function guideStaticPaths(locale: Locale) {
  return (await guidesIn(locale)).map((guide) => ({ params: { slug: slugOf(guide) }, props: { guide } }));
}
