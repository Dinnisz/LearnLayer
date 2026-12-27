import { guidePaths, guidesIn } from '../guides';
import { useDict } from '../i18n';
import { publicPages, siteUrl } from '../seo';

const pt = useDict('pt').routes;
const en = useDict('en').routes;
const absolute = (path: string) => new URL(path, siteUrl).href;

function entries(ptPath?: string, enPath?: string): string[] {
  const urls = [ptPath, enPath].filter((path) => path !== undefined).map(absolute);
  if (urls.length < 2) return urls.map((url) => `  <url><loc>${url}</loc></url>`);
  const [ptUrl, enUrl] = urls;
  const alternates = [
    `<xhtml:link rel="alternate" hreflang="pt-PT" href="${ptUrl}"/>`,
    `<xhtml:link rel="alternate" hreflang="en" href="${enUrl}"/>`,
    `<xhtml:link rel="alternate" hreflang="x-default" href="${ptUrl}"/>`,
  ].join('');
  return urls.map((url) => `  <url><loc>${url}</loc>${alternates}</url>`);
}

export async function GET() {
  const pages = publicPages.flatMap((page) => entries(pt[page], en[page]));
  const ptGuides = (await guidesIn('pt')).map((guide) => guidePaths('pt', guide));
  const enOnly = (await guidesIn('en')).map((guide) => guidePaths('en', guide)).filter((guide) => !guide.altPath);
  const guides = [...ptGuides.flatMap((guide) => entries(guide.path, guide.altPath)), ...enOnly.flatMap((guide) => entries(undefined, guide.path))];
  const xml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">
${[...pages, ...guides].join('\n')}
</urlset>
`;
  return new Response(xml, { headers: { 'Content-Type': 'application/xml; charset=utf-8' } });
}
