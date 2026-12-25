/**
 * The pages are built with euro prices. The server charges in the visitor's currency (backend currencyForCountry:
 * the euro area pays in euros, the UK in pounds (both VAT included), everyone else in USD with tax added), so the page asks /v1/plans, which answers for the
 * same country, and rewrites every price to match what the checkout will show.
 */
type Plan = { id: string; monthlyPriceCents: number; yearlyPriceCents: number | null };
export type LocalPlans = { currency: string; taxIncluded: boolean; plans: Plan[] };

let cached: Promise<LocalPlans | null> | null = null;

export function localPlans(): Promise<LocalPlans | null> {
  cached ??= fetch("/v1/plans", { credentials: "same-origin" })
    .then((response) => (response.ok ? (response.json() as Promise<LocalPlans>) : null))
    .catch(() => null);
  return cached;
}

export function money(lang: string, currency: string, major: number): string {
  return new Intl.NumberFormat(lang, { style: "currency", currency, minimumFractionDigits: 0, maximumFractionDigits: 2 }).format(major);
}

/** month, year, or yearMonth (the yearly price shown per month). Null when the plan has no such price. */
export function localPrice(plans: LocalPlans, lang: string, id: string, period: string): string | null {
  const plan = plans.plans.find((entry) => entry.id === id);
  if (!plan) return null;
  const cents = period === "month" ? plan.monthlyPriceCents : plan.yearlyPriceCents;
  if (cents == null) return null;
  return money(lang, plans.currency, period === "yearMonth" ? cents / 100 / 12 : cents / 100);
}

/** The largest saving of a yearly plan over twelve months, 0 to 1. It differs by currency, so the euro one can't be reused. */
function bestAnnualDiscount({ plans }: LocalPlans): number {
  return Math.max(
    0,
    ...plans.map(({ monthlyPriceCents: month, yearlyPriceCents: year }) => (month && year ? 1 - year / (month * 12) : 0)),
  );
}

/**
 * Rewrites every `[data-price="plan:period"]`, and the yearly saving in `[data-annual-offer]` (its text, with a
 * {discount} placeholder), when the visitor isn't charged in euros.
 */
export async function localizePrices(lang = document.documentElement.lang): Promise<LocalPlans | null> {
  const plans = await localPlans();
  if (!plans || plans.currency === "EUR") return plans;
  for (const node of document.querySelectorAll<HTMLElement>("[data-price]")) {
    const [id, period] = (node.dataset.price ?? "").split(":");
    const text = localPrice(plans, lang, id, period);
    if (text) node.textContent = text;
  }
  const discount = bestAnnualDiscount(plans);
  const percentage = new Intl.NumberFormat(lang, { style: "percent", maximumFractionDigits: 1 });
  for (const node of document.querySelectorAll<HTMLElement>("[data-annual-offer]")) {
    if (discount === 0) node.remove();
    else node.textContent = (node.dataset.annualOffer ?? "").replace("{discount}", percentage.format(-discount));
  }
  return plans;
}
