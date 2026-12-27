// The page of specific questions about the app (src/content/questions), with the plan numbers
// (src/pricing.ts) and the answers it shares with the home page FAQ ({faq.<id>}, src/i18n) filled in.
import { getEntry } from 'astro:content';
import { euroFormatter, useDict, type Locale } from './i18n';
import { planTerms } from './pricing';

export async function questionsPage(locale: Locale) {
  const entry = await getEntry('questions', locale);
  if (!entry?.body || !entry.rendered) throw new Error(`No questions page for ${locale}`);

  const dict = useDict(locale);
  const euro = euroFormatter(dict.lang);
  const { free, plus, pro } = planTerms;
  const values: Record<string, string> = {
    freeMonth: String(free.credits.month),
    freeWeek: String(free.credits.week),
    freeDay: String(free.credits.day),
    plus: euro.format(plus.monthly),
    plusMonth: String(plus.credits.month),
    pro: euro.format(pro.monthly),
    proMonth: String(pro.credits.month),
    ...Object.fromEntries(dict.faq.items.map((item) => [`faq.${item.id}`, item.a])),
  };
  const fill = (text: string) =>
    text.replace(/\{([\w.]+)\}/g, (_, key: string) => {
      if (!(key in values)) throw new Error(`Unknown value {${key}} in the ${locale} questions`);
      return values[key];
    });

  const markdown = fill(entry.body);
  /** Each "### question" and the text below it, without Markdown links: for the structured data. */
  const items = markdown
    .split(/^### /m)
    .slice(1)
    .map((block) => {
      const [question, ...answer] = block.split(/^## /m)[0].trim().split('\n');
      return { q: question.trim(), a: answer.join('\n').trim().replace(/\[([^\]]+)\]\([^)]+\)/g, '$1') };
    });
  return { data: entry.data, html: fill(entry.rendered.html), markdown, items };
}
