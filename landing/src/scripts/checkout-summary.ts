// The order shown beside Paddle's form on /checkout/, worked out from what Paddle.js reports. Amounts come in whole
// units of the currency (23 is €23), tax already split out.

interface Totals {
  subtotal?: number;
  discount?: number;
  tax?: number;
  total?: number;
}

export interface CheckoutData {
  currency_code?: string;
  items?: Array<{ product?: { name?: string }; billing_cycle?: { interval?: string } | null }>;
  totals?: Totals;
  recurring_totals?: Totals | null;
}

export interface OrderSummary {
  /** Text for each data-… element of the page. */
  text: Record<string, string>;
  discounted: boolean;
}

/** The same day one month or one year later, or the last day of that month when it has no such day. */
export function renewalDate(from: Date, interval: "month" | "year"): Date {
  const months = interval === "year" ? 12 : 1;
  const lastDay = new Date(from.getFullYear(), from.getMonth() + months + 1, 0).getDate();
  return new Date(from.getFullYear(), from.getMonth() + months, Math.min(from.getDate(), lastDay));
}

/** Null while Paddle hasn't said what is being bought and for how much. `renewsFrom` is null when the date isn't known. */
export function orderSummary(data: CheckoutData, copy: Record<string, string>, lang: string, renewsFrom: Date | null): OrderSummary | null {
  const item = data.items?.[0];
  const totals = data.totals;
  if (!item?.product?.name || !data.currency_code || typeof totals?.total !== "number") return null;
  const money = new Intl.NumberFormat(lang, { style: "currency", currency: data.currency_code });
  const cycle = item.billing_cycle?.interval;
  const interval = cycle === "year" || cycle === "month" ? cycle : null;
  const yearly = interval === "year";
  const recurring = data.recurring_totals?.total;
  const discount = totals.discount ?? 0;
  // Dollar prices leave the tax out; the euro and pound ones already carry VAT.
  const vat = data.currency_code !== "USD";
  const renewal: string[] = [];
  if (vat && (totals.tax ?? 0) > 0) renewal.push(copy.vatIncluded);
  if (interval && typeof recurring === "number") {
    const price = money.format(recurring);
    const sentence = renewsFrom ? (yearly ? copy.renewsYear : copy.renewsMonth) : yearly ? copy.eachYear : copy.eachMonth;
    const date = renewsFrom ? new Intl.DateTimeFormat(lang, { dateStyle: "long" }).format(renewalDate(renewsFrom, interval)) : "";
    renewal.push(sentence.replace("{date}", date).replace("{price}", price));
  }
  return {
    discounted: discount > 0,
    text: {
      title: item.product.name,
      period: interval ? (yearly ? copy.yearly : copy.monthly) : "",
      price: money.format(totals.total),
      // A first payment with a discount is not what each month costs.
      per: interval && recurring === totals.total ? (yearly ? copy.perYear : copy.perMonth) : copy.today,
      renewal: renewal.join(" "),
      subtotal: money.format(totals.subtotal ?? totals.total),
      discount: money.format(-discount),
      "tax-label": vat ? copy.vat : copy.tax,
      tax: money.format(totals.tax ?? 0),
      total: money.format(totals.total),
    },
  };
}
