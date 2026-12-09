import pt from './pt.json';
import en from './en.json';

export type Locale = 'pt' | 'en';
export type Dict = typeof pt;

const dictionaries: Record<Locale, Dict> = { pt, en };

export function useDict(locale: Locale): Dict {
  return dictionaries[locale];
}

export function otherLocale(locale: Locale): Locale {
  return locale === 'pt' ? 'en' : 'pt';
}

export function euroFormatter(locale: string): Intl.NumberFormat {
  return new Intl.NumberFormat(locale, {
    style: 'currency',
    currency: 'EUR',
    minimumFractionDigits: 0,
    maximumFractionDigits: 2,
  });
}
