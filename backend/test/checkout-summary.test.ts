import { describe, expect, it } from "vitest";
import { orderSummary, renewalDate, type CheckoutData } from "../../landing/src/scripts/checkout-summary";
import en from "../../landing/src/i18n/en.json";
import pt from "../../landing/src/i18n/pt.json";

const plus: CheckoutData = {
  currency_code: "EUR",
  items: [{ product: { name: "LearnLayer Plus" }, billing_cycle: { interval: "month" } }],
  totals: { subtotal: 18.7, discount: 0, tax: 4.3, total: 23 },
  recurring_totals: { subtotal: 18.7, tax: 4.3, total: 23 },
};
const bought = new Date(2026, 11, 27);
/** Intl puts a no-break space before the euro sign. */
const plain = (text: string) => text.replace(/\u00a0/g, " ");

describe("the order beside Paddle's form", () => {
  it("says what is paid today, the tax in it and when it renews", () => {
    const order = orderSummary(plus, pt.checkoutPage, "pt-PT", bought);
    expect(order?.discounted).toBe(false);
    expect(plain(order!.text.price)).toBe("23,00 €");
    expect(order?.text.per).toBe("/ mês");
    expect(plain(order!.text.tax)).toBe("4,30 €");
    expect(plain(order!.text.renewal)).toBe("IVA incluído. Renova a 27 de janeiro de 2027 por 23,00 € e depois todos os meses.");
  });

  it("doesn't call a discounted first payment the monthly price", () => {
    const order = orderSummary({ ...plus, totals: { subtotal: 18.7, discount: 3.74, tax: 3.44, total: 18.4 } }, pt.checkoutPage, "pt-PT", bought);
    expect(order?.discounted).toBe(true);
    expect(order?.text.per).toBe("hoje");
    expect(plain(order!.text.renewal)).toContain("por 23,00 €");
  });

  it("calls it tax, not VAT, in dollars", () => {
    const order = orderSummary({ ...plus, currency_code: "USD" }, en.checkoutPage, "en", bought);
    expect(order?.text["tax-label"]).toBe("Tax");
    expect(order?.text.renewal).not.toContain("VAT");
  });

  it("leaves the date out when it isn't known", () => {
    expect(plain(orderSummary(plus, en.checkoutPage, "en", null)!.text.renewal)).toBe("VAT included. Renews every month for €23.00.");
  });

  it("shows nothing before Paddle sends the amounts", () => {
    expect(orderSummary({ currency_code: "EUR", items: [] }, pt.checkoutPage, "pt-PT", bought)).toBeNull();
  });

  it("renews on the last day of a shorter month", () => {
    expect(renewalDate(new Date(2027, 0, 31), "month")).toEqual(new Date(2027, 1, 28));
    expect(renewalDate(new Date(2028, 1, 29), "year")).toEqual(new Date(2029, 1, 28));
  });
});
