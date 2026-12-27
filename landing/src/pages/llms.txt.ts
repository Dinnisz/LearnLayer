// A plain-text summary for AI assistants that look for one (llmstxt.org). Google says it does not use this file.
import { useDict } from '../i18n';
import { aboutSections } from '../about';
import { publicPages, siteUrl } from '../seo';

const dict = useDict('en');
const pt = useDict('pt');
const plain = (html: string) => html.replace(/<[^>]+>/g, '');

export function GET() {
  const sections = aboutSections('en').map((section) => `## ${section.h}\n\n${section.p.map(plain).join('\n\n')}`);
  const questions = dict.faq.items.map((item) => `### ${item.q}\n\n${item.a}`);
  const titles = {
    home: 'Home',
    about: dict.aboutPage.title,
    pricing: dict.pricingPage.title,
    download: dict.downloadPage.title,
    privacy: dict.legal.privacy.title,
    terms: dict.legal.terms.title,
  };
  const links = publicPages.map(
    (page) => `- [${titles[page]}](${new URL(dict.routes[page], siteUrl)}) ([pt-PT](${new URL(pt.routes[page], siteUrl)}))`,
  );
  const text = [`# LearnLayer`, `> ${dict.aboutPage.lead}`, ...sections, `## ${dict.faq.title.replace(/\.$/, '')}`, ...questions, `## Pages`, links.join('\n')];
  return new Response(`${text.join('\n\n')}\n`, { headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
}
