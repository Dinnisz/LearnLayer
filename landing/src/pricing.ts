// Public pricing and credit windows match backend/src/config.ts and backend/wrangler.toml.
export const planTerms = {
  free: { monthly: 0, annual: 0, credits: { month: 30, week: 8, day: 3 } },
  plus: { monthly: 20, annual: 190, credits: { month: 700, week: 175, day: 70 } },
  pro: { monthly: 50, annual: 480, credits: { month: 1600, week: 400, day: 160 } },
} as const;

export type PricingPlan = keyof typeof planTerms;

export function annualDiscount({ monthly, annual }: (typeof planTerms)[PricingPlan]): number {
  return monthly ? (monthly * 12 - annual) / (monthly * 12) : 0;
}
