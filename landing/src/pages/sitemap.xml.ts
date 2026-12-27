import { useDict } from '../i18n';
import { publicPages, siteUrl } from '../seo';

const pt = useDict('pt').routes;
const en = useDict('en').routes;

export function GET() {
  const urls = publicPages.flatMap((page) => {
    const [ptUrl, enUrl] = [pt[page], en[page]].map((path) => new URL(path, siteUrl).href);
    const alternates = [
      `<xhtml:link rel="alternate" hreflang="pt-PT" href="${ptUrl}"/>`,
      `<xhtml:link rel="alternate" hreflang="en" href="${enUrl}"/>`,
      `<xhtml:link rel="alternate" hreflang="x-default" href="${ptUrl}"/>`,
    ].join('');
    return [ptUrl, enUrl].map((url) => `  <url><loc>${url}</loc>${alternates}</url>`);
  });
  const xml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">
${urls.join('\n')}
</urlset>
`;
  return new Response(xml, { headers: { 'Content-Type': 'application/xml; charset=utf-8' } });
}
