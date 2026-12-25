import type { AppConfig, Currency } from "./config";
import type { Env, PaidPlanId, Repo, Subscription } from "./types";

export interface CheckoutResult {
  url: string | null;
  stub: boolean;
  unpriced: boolean;
  misconfigured: boolean;
  transactionId: string | null;
}

export function paddleBase(env: Env): string {
  return (env.PADDLE_API_BASE || "https://sandbox-api.paddle.com").replace(/\/$/, "");
}

export function isSandboxPaddle(env: Env): boolean {
  return paddleBase(env).includes("sandbox-api.paddle.com");
}

/**
 * Whether this server may call Paddle at all. Sandbox always may. Live Paddle (real money) only when PADDLE_LIVE is
 * "1", set on purpose in the production config once the live account, prices and webhook exist
 * (docs/LANCAMENTO-PRODUCAO.md): a live key or host on its own is not enough.
 */
export function paddleAllowed(env: Env): boolean {
  return isSandboxPaddle(env) || env.PADDLE_LIVE?.trim() === "1";
}

/** Builds a Paddle Billing transaction. Live Paddle only with PADDLE_LIVE (paddleAllowed). */
export async function createCheckout(
  env: Env,
  config: AppConfig,
  user: { id: string; email: string },
  interval: "month" | "year",
  plan: PaidPlanId = "plus",
  currency: Currency = "EUR",
  promo: { code: string; discountId: string | null } | null = null,
): Promise<CheckoutResult> {
  const none = { url: null, stub: false, unpriced: false, misconfigured: false, transactionId: null };
  const priced = config.plans[plan].prices[currency];
  if (interval === "year" && priced.year == null) return { ...none, unpriced: true };
  if (!paddleAllowed(env)) return { ...none, misconfigured: true };
  const priceId = priceFor(env, plan, interval, currency);
  if (!env.PADDLE_API_KEY || !priceId) return { ...none, stub: true };
  const response = await fetch(`${paddleBase(env)}/transactions`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${env.PADDLE_API_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      items: [{ price_id: priceId, quantity: 1 }],
      custom_data: promo ? { user_id: user.id, promo_code: promo.code } : { user_id: user.id },
      ...(promo?.discountId ? { discount_id: promo.discountId } : {}),
      customer: { email: user.email },
      collection_mode: "automatic",
    }),
  });
  if (!response.ok) return { ...none, misconfigured: true };
  const payload = (await response.json()) as { data?: { id?: string; checkout?: { url?: string } } };
  const transactionId = payload.data?.id ?? null;
  const url = payload.data?.checkout?.url ?? null;
  // Paddle.js opens the checkout from the transaction id, so a missing default payment link is fine.
  return { ...none, url, transactionId, misconfigured: transactionId == null };
}

export function priceFor(
  env: Env,
  plan: PaidPlanId,
  interval: "month" | "year",
  currency: Currency = "EUR",
): string | undefined {
  if (currency === "GBP") {
    if (plan === "pro") return interval === "year" ? env.PADDLE_PRICE_GBP_PRO_YEARLY : env.PADDLE_PRICE_GBP_PRO_MONTHLY;
    return interval === "year" ? env.PADDLE_PRICE_GBP_YEARLY : env.PADDLE_PRICE_GBP_MONTHLY;
  }
  if (currency === "USD") {
    if (plan === "pro") return interval === "year" ? env.PADDLE_PRICE_USD_PRO_YEARLY : env.PADDLE_PRICE_USD_PRO_MONTHLY;
    return interval === "year" ? env.PADDLE_PRICE_USD_YEARLY : env.PADDLE_PRICE_USD_MONTHLY;
  }
  if (plan === "pro") return interval === "year" ? env.PADDLE_PRICE_PRO_YEARLY : env.PADDLE_PRICE_PRO_MONTHLY;
  return interval === "year" ? env.PADDLE_PRICE_YEARLY : env.PADDLE_PRICE_MONTHLY;
}

/** Which plan a Paddle price id buys, or null for any other price. Maps the EUR, USD and GBP ids. */
export function planForPrice(env: Env, priceId: string | undefined): PaidPlanId | null {
  if (!priceId) return null;
  const pro = [
    env.PADDLE_PRICE_PRO_MONTHLY,
    env.PADDLE_PRICE_PRO_YEARLY,
    env.PADDLE_PRICE_USD_PRO_MONTHLY,
    env.PADDLE_PRICE_USD_PRO_YEARLY,
    env.PADDLE_PRICE_GBP_PRO_MONTHLY,
    env.PADDLE_PRICE_GBP_PRO_YEARLY,
  ];
  const plus = [
    env.PADDLE_PRICE_MONTHLY,
    env.PADDLE_PRICE_YEARLY,
    env.PADDLE_PRICE_USD_MONTHLY,
    env.PADDLE_PRICE_USD_YEARLY,
    env.PADDLE_PRICE_GBP_MONTHLY,
    env.PADDLE_PRICE_GBP_YEARLY,
  ];
  if (pro.includes(priceId)) return "pro";
  if (plus.includes(priceId)) return "plus";
  return null;
}

/** Opens Paddle’s customer portal for the subscription. Live Paddle only with PADDLE_LIVE. */
export async function createCustomerPortal(env: Env, customerId: string): Promise<string | null> {
  if (!env.PADDLE_API_KEY || !paddleAllowed(env)) return null;
  try {
    const response = await fetch(`${paddleBase(env)}/customers/${encodeURIComponent(customerId)}/portal-sessions`, {
      method: "POST",
      headers: { Authorization: `Bearer ${env.PADDLE_API_KEY}`, "Content-Type": "application/json" },
      body: "{}",
    });
    if (!response.ok) return null;
    const payload = (await response.json()) as { data?: { urls?: { general?: { overview?: string } } } };
    const url = payload.data?.urls?.general?.overview;
    return typeof url === "string" && url.startsWith("https://") ? url : null;
  } catch {
    return null;
  }
}

export type DiscountResult =
  | { ok: true; discountId: string | null }
  | { ok: false; reason: "live_refused" | "failed" };

/**
 * Creates an influencer code as a Paddle percentage discount that buyers can also type in
 * Paddle's own checkout. months = how many billing periods it lasts; null = every payment.
 * Without an API key (tests, local) nothing is sent and the code is kept locally only.
 */
export async function createPaddleDiscount(
  env: Env,
  code: { code: string; label: string; percent: number; months: number | null },
): Promise<DiscountResult> {
  if (!env.PADDLE_API_KEY) return { ok: true, discountId: null };
  if (!paddleAllowed(env)) return { ok: false, reason: "live_refused" };
  try {
    const response = await fetch(`${paddleBase(env)}/discounts`, {
      method: "POST",
      headers: { Authorization: `Bearer ${env.PADDLE_API_KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        type: "percentage",
        amount: String(code.percent),
        description: `Influencer: ${code.label}`.slice(0, 500),
        code: code.code,
        enabled_for_checkout: true,
        recur: code.months !== 1,
        maximum_recurring_intervals: code.months == null || code.months === 1 ? null : code.months,
        custom_data: { source: "learnlayer-admin" },
      }),
    });
    if (!response.ok) return { ok: false, reason: "failed" };
    const body = (await response.json()) as { data?: { id?: string } };
    return body.data?.id ? { ok: true, discountId: body.data.id } : { ok: false, reason: "failed" };
  } catch {
    return { ok: false, reason: "failed" };
  }
}

/** Turns a Paddle discount on or off. Archived codes stop working in every checkout. */
export async function setPaddleDiscountActive(env: Env, discountId: string | null, active: boolean): Promise<boolean> {
  if (!discountId || !env.PADDLE_API_KEY) return true;
  if (!paddleAllowed(env)) return false;
  try {
    const response = await fetch(`${paddleBase(env)}/discounts/${encodeURIComponent(discountId)}`, {
      method: "PATCH",
      headers: { Authorization: `Bearer ${env.PADDLE_API_KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({ status: active ? "active" : "archived" }),
    });
    return response.ok;
  } catch {
    return false;
  }
}

interface PaddleData {
  id?: string;
  status?: string;
  customer_id?: string;
  custom_data?: { user_id?: string; promo_code?: string };
  discount_id?: string | null;
  currency_code?: string;
  details?: { totals?: { grand_total?: string } };
  billing_cycle?: { interval?: string };
  current_billing_period?: { ends_at?: string };
  subscription_id?: string;
  items?: Array<{ price?: { id?: string }; price_id?: string }>;
}

export interface PaddleNotification {
  event_id?: string;
  event_type?: string;
  occurred_at?: string;
  data?: PaddleData;
}

/** Every price id a Paddle event carries, in order. */
function eventPriceIds(data: PaddleData): string[] {
  return (data.items ?? [])
    .map((item) => item.price?.id ?? item.price_id)
    .filter((id): id is string => typeof id === "string" && id.length > 0);
}

/**
 * Applies one verified Paddle event. Only subscription.* events change a plan: a completed transaction is
 * recorded for influencer codes and nothing else, because any product in the Paddle account (opened with the
 * public client token) produces one. A subscription event must carry one of our eight price ids; one without
 * any price may only update a subscription this account already has. An event for a different Paddle
 * customer than the one on file is refused.
 */
export async function applyPaddleNotification(repo: Repo, notification: PaddleNotification, now: Date, env?: Env): Promise<boolean> {
  const type = notification.event_type ?? "";
  const isSubscription = type.startsWith("subscription.");
  if (!isSubscription && type !== "transaction.completed") return false;
  const data = notification.data ?? {};
  let userId = data.custom_data?.user_id ?? null;
  if (!userId && data.customer_id) userId = await repo.findUserIdByPaddleCustomer(data.customer_id);
  if (!isSubscription) {
    await recordPromo(repo, data, userId, notification.occurred_at, now);
    return false;
  }
  if (!userId || !data.id) return false;
  const existing = await repo.getSubscription(userId);
  // Paddle does not guarantee order. An older event must not undo a newer one (e.g. a late
  // "active" after "canceled").
  const occurred = notification.occurred_at ? new Date(notification.occurred_at) : null;
  if (existing && occurred && !Number.isNaN(occurred.getTime()) && occurred < existing.updatedAt) return false;
  if (existing?.paddleCustomerId && data.customer_id && existing.paddleCustomerId !== data.customer_id) return false;
  const priceIds = eventPriceIds(data);
  const plans = env ? priceIds.map((id) => planForPrice(env, id)) : [];
  let plan: PaidPlanId;
  if (plans.includes("pro")) plan = "pro";
  else if (plans.includes("plus")) plan = "plus";
  else if (priceIds.length === 0 && existing && existing.plan !== "free" && existing.paddleSubscriptionId === data.id) plan = existing.plan;
  else return false;
  const status = data.status ?? existing?.status ?? "active";
  const interval = data.billing_cycle?.interval === "year" ? "year" : data.billing_cycle?.interval === "month" ? "month" : existing?.interval ?? "month";
  const endRaw = data.current_billing_period?.ends_at;
  const end = endRaw ? new Date(endRaw) : null;
  const currentPeriodEnd = end && !Number.isNaN(end.getTime()) ? end : existing?.currentPeriodEnd ?? null;
  const subscription: Subscription = {
    userId,
    plan,
    status,
    interval,
    paddleCustomerId: data.customer_id ?? existing?.paddleCustomerId ?? null,
    paddleSubscriptionId: data.id,
    currentPeriodEnd,
    updatedAt: occurred && !Number.isNaN(occurred.getTime()) ? occurred : now,
  };
  await repo.upsertSubscription(subscription);
  return true;
}

/** Keeps each completed payment that used an influencer code, typed in our checkout or Paddle's. */
async function recordPromo(repo: Repo, data: PaddleData, userId: string | null, occurredAt: string | undefined, now: Date): Promise<void> {
  // The discount id is what proves the code was applied; custom_data only says it was asked for.
  if (!data.id || !data.discount_id) return;
  const promo = await repo.findPromoCodeByDiscount(data.discount_id);
  if (!promo) return;
  const total = Number.parseInt(data.details?.totals?.grand_total ?? "0", 10);
  const at = occurredAt ? new Date(occurredAt) : now;
  await repo.recordPromoPayment({
    transactionId: data.id,
    code: promo.code,
    userId,
    totalCents: Number.isFinite(total) ? total : 0,
    currency: (data.currency_code ?? "EUR").toUpperCase().slice(0, 3),
    createdAt: Number.isNaN(at.getTime()) ? now : at,
  });
}

export type CancelResult = "canceled" | "skipped" | "failed";

/**
 * Cancels a subscription immediately, used before an account is erased so nobody is
 * billed for a deleted account. Without an API key (tests, local) there is nothing to
 * cancel. Live Paddle only with PADDLE_LIVE, like the rest of this file.
 */
export async function cancelSubscription(env: Env, subscriptionId: string | null): Promise<CancelResult> {
  if (!subscriptionId) return "skipped";
  if (!env.PADDLE_API_KEY) return "skipped";
  if (!paddleAllowed(env)) return "failed";
  try {
    const response = await fetch(`${paddleBase(env)}/subscriptions/${encodeURIComponent(subscriptionId)}/cancel`, {
      method: "POST",
      headers: { Authorization: `Bearer ${env.PADDLE_API_KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({ effective_from: "immediately" }),
    });
    // Already canceled counts as done.
    if (response.ok) return "canceled";
    const text = await response.text();
    return text.includes("subscription_locked_canceled") || text.includes("already_canceled") ? "canceled" : "failed";
  } catch {
    return "failed";
  }
}

/** The live state of one subscription, as Paddle returns it. Amounts are strings in the smallest unit. */
interface PaddleSubscription extends PaddleData {
  updated_at?: string;
  next_billed_at?: string | null;
  scheduled_change?: { action?: string; effective_at?: string } | null;
  items?: Array<{ price?: { id?: string }; price_id?: string; quantity?: number }>;
}

interface PaddlePreview extends PaddleSubscription {
  immediate_transaction?: { details?: { totals?: PaddleTotals } } | null;
  recurring_transaction_details?: { totals?: PaddleTotals } | null;
  update_summary?: { result?: { action?: string } } | null;
}

interface PaddleTotals {
  grand_total?: string;
  currency_code?: string;
}

/** What moving to Pro costs, asked to Paddle for this subscription. Tax included, credit for the unused Plus time taken off. */
export interface UpgradeQuote {
  dueNowCents: number;
  currency: string;
  interval: "month" | "year";
  /** What each renewal costs and when the next one is. Null when the subscription is set to end. */
  renewalCents: number | null;
  renewsAt: string | null;
  /** Set when the student already canceled: Pro then runs until this date and does not renew. */
  endsAt: string | null;
}

export type UpgradeFailure =
  | "not_configured"
  /** Not an active Plus subscription in Paddle (past due, paused, canceled, or some other product). */
  | "not_upgradable"
  /** Paddle already bills Pro. `current` carries its state so the account can catch up. */
  | "already_pro"
  /** The charge would be more than the student agreed to. */
  | "amount_changed"
  | "declined"
  /** Paddle refused, so nothing changed and nothing was charged. */
  | "failed"
  /** No readable answer to the change itself: it may or may not have gone through. */
  | "unconfirmed";

type Refused = { ok: false; reason: UpgradeFailure; current?: PaddleSubscription };
type UpgradePlan = { items: Array<{ price_id: string; quantity: number }>; interval: "month" | "year" };

/** The Pro price billed like this Plus price: same interval and same currency. */
function proPriceLike(env: Env, plusPriceId: string): { priceId: string; interval: "month" | "year" } | null {
  for (const currency of ["EUR", "USD", "GBP"] as const) {
    for (const interval of ["month", "year"] as const) {
      if (priceFor(env, "plus", interval, currency) !== plusPriceId) continue;
      const priceId = priceFor(env, "pro", interval, currency);
      return priceId ? { priceId, interval } : null;
    }
  }
  return null;
}

async function paddleSubscriptionCall(env: Env, path: string, method: "GET" | "PATCH", body?: unknown): Promise<{ status: number; data: unknown; code: string | null }> {
  const response = await fetch(`${paddleBase(env)}/subscriptions/${path}`, {
    method,
    headers: { Authorization: `Bearer ${env.PADDLE_API_KEY}`, "Content-Type": "application/json" },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const payload = (await response.json().catch(() => null)) as { data?: unknown; error?: { code?: string } } | null;
  return { status: response.status, data: payload?.data ?? null, code: payload?.error?.code ?? null };
}

/** Reads the subscription from Paddle, not from our copy, and works out the items it would have on Pro. */
async function planUpgrade(env: Env, subscriptionId: string): Promise<{ ok: true; plan: UpgradePlan } | Refused> {
  const read = await paddleSubscriptionCall(env, encodeURIComponent(subscriptionId), "GET");
  if (read.status !== 200 || !read.data) return { ok: false, reason: "failed" };
  const current = read.data as PaddleSubscription;
  if (current.status !== "active") return { ok: false, reason: "not_upgradable" };
  const ids = eventPriceIds(current);
  if (ids.some((id) => planForPrice(env, id) === "pro")) return { ok: false, reason: "already_pro", current };
  const plusId = ids.find((id) => planForPrice(env, id) === "plus");
  const pro = plusId ? proPriceLike(env, plusId) : null;
  if (!pro) return { ok: false, reason: "not_upgradable" };
  // Paddle replaces the whole list, so Plus becomes Pro and anything else stays as it is.
  const items = (current.items ?? []).flatMap((item) => {
    const id = item.price?.id ?? item.price_id;
    return id ? [{ price_id: id === plusId ? pro.priceId : id, quantity: item.quantity ?? 1 }] : [];
  });
  return { ok: true, plan: { items, interval: pro.interval } };
}

/** The same body for the preview and for the change, so the amount shown is the amount charged. */
function upgradeBody(plan: UpgradePlan) {
  return { items: plan.items, proration_billing_mode: "prorated_immediately", on_payment_failure: "prevent_change" };
}

function cents(value: string | undefined): number | null {
  return value != null && /^\d+$/.test(value) ? Number.parseInt(value, 10) : null;
}

async function quoteUpgrade(env: Env, subscriptionId: string, plan: UpgradePlan): Promise<{ ok: true; quote: UpgradeQuote } | Refused> {
  const preview = await paddleSubscriptionCall(env, `${encodeURIComponent(subscriptionId)}/preview`, "PATCH", upgradeBody(plan));
  if (preview.status !== 200 || !preview.data) return { ok: false, reason: "failed" };
  const data = preview.data as PaddlePreview;
  const now = data.immediate_transaction?.details?.totals;
  // Without an amount from Paddle there is nothing honest to show, unless Paddle says the change leaves a credit.
  const due = cents(now?.grand_total) ?? (!data.immediate_transaction && data.update_summary?.result?.action === "credit" ? 0 : null);
  const renewal = data.recurring_transaction_details?.totals;
  const currency = now?.currency_code ?? renewal?.currency_code ?? data.currency_code;
  if (due == null || !currency) return { ok: false, reason: "failed" };
  const ending = data.scheduled_change?.action === "cancel" || data.scheduled_change?.action === "pause";
  return {
    ok: true,
    quote: {
      dueNowCents: due,
      currency,
      interval: plan.interval,
      renewalCents: ending ? null : cents(renewal?.grand_total),
      renewsAt: ending ? null : data.next_billed_at ?? null,
      endsAt: ending ? data.scheduled_change?.effective_at ?? null : null,
    },
  };
}

/** What moving this Plus subscription to Pro would cost now. Changes nothing and charges nothing. */
export async function previewUpgradeToPro(env: Env, subscriptionId: string): Promise<{ ok: true; quote: UpgradeQuote } | Refused> {
  if (!env.PADDLE_API_KEY || !paddleAllowed(env)) return { ok: false, reason: "not_configured" };
  try {
    const planned = await planUpgrade(env, subscriptionId);
    return planned.ok ? await quoteUpgrade(env, subscriptionId, planned.plan) : planned;
  } catch {
    return { ok: false, reason: "failed" };
  }
}

/**
 * Moves the existing subscription from Plus to Pro. It never creates a second one: the Plus price is swapped for the Pro
 * price on the same subscription, Paddle takes off the unused Plus time and charges the rest to the payment method on
 * file. A refused payment leaves the subscription on Plus. Asked again when it is already Pro, it charges nothing.
 */
export async function upgradeToPro(env: Env, subscriptionId: string, maxDueCents: number): Promise<{ ok: true; subscription: PaddleSubscription } | Refused> {
  if (!env.PADDLE_API_KEY || !paddleAllowed(env)) return { ok: false, reason: "not_configured" };
  let planned: Awaited<ReturnType<typeof planUpgrade>>;
  try {
    planned = await planUpgrade(env, subscriptionId);
    if (!planned.ok) return planned;
    const quoted = await quoteUpgrade(env, subscriptionId, planned.plan);
    if (!quoted.ok) return quoted;
    // The unused Plus time only shrinks the amount as the days go by; more than what was shown means a renewal came in between.
    if (quoted.quote.dueNowCents > maxDueCents) return { ok: false, reason: "amount_changed" };
  } catch {
    return { ok: false, reason: "failed" };
  }
  try {
    const changed = await paddleSubscriptionCall(env, encodeURIComponent(subscriptionId), "PATCH", upgradeBody(planned.plan));
    if (changed.status === 200 && changed.data) return { ok: true, subscription: changed.data as PaddleSubscription };
    if (changed.code === "subscription_payment_declined") return { ok: false, reason: "declined" };
    return { ok: false, reason: changed.status >= 400 && changed.status < 500 ? "failed" : "unconfirmed" };
  } catch {
    return { ok: false, reason: "unconfirmed" };
  }
}

/**
 * Applies the subscription Paddle just returned, through the same rules as its webhook, so Pro is on right away. The
 * webhook for the same change arrives later and finds nothing left to do.
 */
export async function applySubscriptionState(repo: Repo, env: Env, userId: string, subscription: PaddleSubscription, now: Date): Promise<boolean> {
  return applyPaddleNotification(
    repo,
    { event_type: "subscription.updated", occurred_at: subscription.updated_at, data: { ...subscription, custom_data: { user_id: userId } } },
    now,
    env,
  );
}

export type RefundResult =
  | { ok: true; adjustmentId: string | null; transactionId: string; status: string | null }
  | { ok: false; reason: "no_subscription" | "not_configured" | "live_refused" | "no_transaction" | "failed" };

/**
 * Asks Paddle to refund the latest completed payment of a subscription in full.
 * Paddle may hold the refund for its own approval; the returned status says so.
 * Live Paddle only with PADDLE_LIVE, like the rest of this file.
 */
export async function refundLatest(env: Env, subscriptionId: string | null, reason: string): Promise<RefundResult> {
  if (!subscriptionId) return { ok: false, reason: "no_subscription" };
  if (!env.PADDLE_API_KEY) return { ok: false, reason: "not_configured" };
  if (!paddleAllowed(env)) return { ok: false, reason: "live_refused" };
  const headers = { Authorization: `Bearer ${env.PADDLE_API_KEY}`, "Content-Type": "application/json" };
  try {
    const query = new URLSearchParams({ subscription_id: subscriptionId, status: "completed", order_by: "billed_at[DESC]", per_page: "1" });
    const listed = await fetch(`${paddleBase(env)}/transactions?${query}`, { headers });
    if (!listed.ok) return { ok: false, reason: "failed" };
    const transactions = (await listed.json()) as { data?: Array<{ id?: string }> };
    const transactionId = transactions.data?.[0]?.id;
    if (!transactionId) return { ok: false, reason: "no_transaction" };
    const response = await fetch(`${paddleBase(env)}/adjustments`, {
      method: "POST",
      headers,
      body: JSON.stringify({ action: "refund", type: "full", transaction_id: transactionId, reason }),
    });
    if (!response.ok) return { ok: false, reason: "failed" };
    const body = (await response.json()) as { data?: { id?: string; status?: string } };
    return { ok: true, adjustmentId: body.data?.id ?? null, transactionId, status: body.data?.status ?? null };
  } catch {
    return { ok: false, reason: "failed" };
  }
}

/** The pound prices are in use only once all four ids are set. */
export function gbpPriced(env: Env): boolean {
  return Boolean(
    env.PADDLE_PRICE_GBP_MONTHLY && env.PADDLE_PRICE_GBP_YEARLY && env.PADDLE_PRICE_GBP_PRO_MONTHLY && env.PADDLE_PRICE_GBP_PRO_YEARLY,
  );
}
