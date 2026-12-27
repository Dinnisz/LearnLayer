// What search engines and AI assistants read: the public pages (sitemap.xml, llms.txt) and the structured data.
import { downloads } from './downloads';
import { useDict, type Dict, type Locale } from './i18n';
import { planTerms } from './pricing';

export const siteUrl = 'https://getlearnlayer.com';

/** Proves to Google Search Console that the site is ours. Public by design; removing it ends the verification. */
export const googleSiteVerification = 'Wz00dDb5y51dOfTwVtsQrCsicB5sQwwl1Z2G3UMjM2w';

/** Official profiles elsewhere. Only addresses that exist and are ours. */
const officialProfiles: string[] = [downloads.allVersions.replace(/\/releases\/latest$/, '')];

/** The pages worth finding, by their key in `routes`. */
export const publicPages = ['home', 'about', 'questions', 'guides', 'pricing', 'download', 'privacy', 'terms'] as const satisfies readonly (keyof Dict['routes'])[];

const absolute = (path: string) => new URL(path, siteUrl).href;

/** schema.org data. Every page says who we are; the home page adds the app and its questions. */
export function siteGraph(locale: Locale, isHome: boolean) {
  const dict = useDict(locale);
  const organization = {
    '@type': 'Organization',
    '@id': `${siteUrl}/#organization`,
    name: 'LearnLayer',
    url: `${siteUrl}/`,
    logo: absolute('/brand/symbol-512.png'),
    email: 'ola@getlearnlayer.com',
    founder: { '@type': 'Person', name: 'Dinis Santos' },
    sameAs: officialProfiles,
  };
  const website = {
    '@type': 'WebSite',
    '@id': `${siteUrl}/#website`,
    name: 'LearnLayer',
    alternateName: ['Learn Layer', 'getlearnlayer.com'],
    url: `${siteUrl}/`,
    inLanguage: ['pt-PT', 'en'],
    publisher: { '@id': organization['@id'] },
  };
  if (!isHome) return { '@context': 'https://schema.org', '@graph': [organization, website] };

  const app = {
    '@type': 'SoftwareApplication',
    '@id': `${siteUrl}/#app`,
    name: 'LearnLayer',
    description: dict.aboutPage.lead,
    applicationCategory: 'EducationalApplication',
    operatingSystem: 'Windows 10, Windows 11, macOS 13',
    url: absolute(dict.routes.home),
    downloadUrl: absolute(dict.routes.download),
    image: absolute('/og-image.png'),
    publisher: { '@id': organization['@id'] },
    offers: dict.pricing.plans.map((plan) => ({
      '@type': 'Offer',
      name: plan.name,
      price: planTerms[plan.id as keyof typeof planTerms].monthly,
      priceCurrency: 'EUR',
      url: absolute(dict.routes.pricing),
    })),
  };
  const faq = {
    '@type': 'FAQPage',
    '@id': `${absolute(dict.routes.home)}#faq`,
    inLanguage: dict.lang,
    mainEntity: dict.faq.items.map((item) => ({
      '@type': 'Question',
      name: item.q,
      acceptedAnswer: { '@type': 'Answer', text: item.a },
    })),
  };
  return { '@context': 'https://schema.org', '@graph': [organization, website, app, faq] };
}

/** schema.org data for the page of specific questions. */
export function questionsGraph(locale: Locale, items: { q: string; a: string }[]) {
  const dict = useDict(locale);
  const { '@graph': site } = siteGraph(locale, false);
  const faq = {
    '@type': 'FAQPage',
    '@id': `${absolute(dict.routes.questions)}#faq`,
    inLanguage: dict.lang,
    mainEntity: items.map((item) => ({ '@type': 'Question', name: item.q, acceptedAnswer: { '@type': 'Answer', text: item.a } })),
  };
  return { '@context': 'https://schema.org', '@graph': [...site, faq] };
}

/** The clips used in the guides: recordings of the app, with its English voice. */
const guideVideos = {
  bread: { duration: 'PT29S', inLanguage: 'en', uploadDate: '2026-12-27T00:00:00Z' },
  balloons: { duration: 'PT28S', inLanguage: 'en', uploadDate: '2026-12-27T00:00:00Z' },
};

/** schema.org data for one guide: the article, its clips, who wrote it and where it sits on the site. */
export function articleGraph(locale: Locale, article: { title: string; description: string; path: string; updated: Date; videos: (keyof typeof guideVideos)[] }) {
  const dict = useDict(locale);
  const { '@graph': site } = siteGraph(locale, false);
  const url = absolute(article.path);
  return {
    '@context': 'https://schema.org',
    '@graph': [
      ...site,
      {
        '@type': 'Article',
        '@id': `${url}#article`,
        headline: article.title,
        description: article.description,
        url,
        inLanguage: dict.lang,
        dateModified: article.updated.toISOString().slice(0, 10),
        image: absolute('/og-image.png'),
        author: { '@id': `${siteUrl}/#organization` },
        publisher: { '@id': `${siteUrl}/#organization` },
      },
      ...article.videos.map((key) => ({
        '@type': 'VideoObject',
        ...dict.guidesPage.videos[key],
        ...guideVideos[key],
        contentUrl: absolute(`/guides/analogy-${key}-voice.mp4`),
        thumbnailUrl: absolute(`/guides/analogy-${key}-poster.webp`),
      })),
      {
        '@type': 'BreadcrumbList',
        itemListElement: [
          { '@type': 'ListItem', position: 1, name: dict.guidesPage.title, item: absolute(dict.routes.guides) },
          { '@type': 'ListItem', position: 2, name: article.title, item: url },
        ],
      },
    ],
  };
}
