// The "What is LearnLayer?" copy with the prices filled in, for the page and for llms.txt.
import { euroFormatter, useDict, type Locale } from './i18n';
import { planTerms } from './pricing';

export function aboutSections(locale: Locale) {
  const dict = useDict(locale);
  const euro = euroFormatter(dict.lang);
  const fill = (text: string) =>
    text
      .replace('{free}', String(planTerms.free.credits.month))
      .replace('{plus}', euro.format(planTerms.plus.monthly))
      .replace('{pro}', euro.format(planTerms.pro.monthly));
  return dict.aboutPage.sections.map((section) => ({ h: section.h, p: section.p.map(fill) }));
}
