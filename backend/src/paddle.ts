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

/** Builds a Paddle Billing transaction. Live hosts are refused: this build is sandbox only. */
export async function createCheckout(
  env: Env,
  config: AppConfig,
  user: { id: string; email: string },
  interval: "month" | "year",
  plan: PaidPlanId = "plus",
  currency: Currency = "EUR",
): Promise<CheckoutResult> {
  const none = { url: null, stub: false, unpriced: false, misconfigured: false, transactionId: null };
  const priced = config.plans[plan].prices[currency];
  if (interval === "year" && priced.year == null) return { ...none, unpriced: true };
  if (!isSandboxPaddle(env)) return { ...none, misconfigured: true };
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
      custom_data: { user_id: user.id },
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
  if (currency === "USD") {
    if (plan === "pro") return interval === "year" ? env.PADDLE_PRICE_USD_PRO_YEARLY : env.PADDLE_PRICE_USD_PRO_MONTHLY;
    return interval === "year" ? env.PADDLE_PRICE_USD_YEARLY : env.PADDLE_PRICE_USD_MONTHLY;
  }
  if (plan === "pro") return interval === "year" ? env.PADDLE_PRICE_PRO_YEARLY : env.PADDLE_PRICE_PRO_MONTHLY;
  return interval === "year" ? env.PADDLE_PRICE_YEARLY : env.PADDLE_PRICE_MONTHLY;
}

/** Which plan a Paddle price id buys. Unknown prices keep what the account had, or Plus. Maps all 8 EUR+USD ids. */
export function planForPrice(env: Env, priceId: string | undefined): PaidPlanId | null {
  if (!priceId) return null;
  const pro = [
    env.PADDLE_PRICE_PRO_MONTHLY,
    env.PADDLE_PRICE_PRO_YEARLY,
    env.PADDLE_PRICE_USD_PRO_MONTHLY,
    env.PADDLE_PRICE_USD_PRO_YEARLY,
  ];
  const plus = [
    env.PADDLE_PRICE_MONTHLY,
    env.PADDLE_PRICE_YEARLY,
    env.PADDLE_PRICE_USD_MONTHLY,
    env.PADDLE_PRICE_USD_YEARLY,
  ];
  if (pro.includes(priceId)) return "pro";
  if (plus.includes(priceId)) return "plus";
  return null;
}

/** Opens Paddle’s customer portal for the sandbox subscription. Live hosts stay refused. */
export async function createCustomerPortal(env: Env, customerId: string): Promise<string | null> {
  if (!env.PADDLE_API_KEY || !isSandboxPaddle(env)) return null;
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

interface PaddleData {
  id?: string;
  status?: string;
  customer_id?: string;
  custom_data?: { user_id?: string };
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

export async function applyPaddleNotification(repo: Repo, notification: PaddleNotification, now: Date, env?: Env): Promise<boolean> {
  const type = notification.event_type ?? "";
  const handled = type.startsWith("subscription.") || type === "transaction.completed";
  if (!handled) return false;
  const data = notification.data ?? {};
  let userId = data.custom_data?.user_id ?? null;
  if (!userId && data.customer_id) userId = await repo.findUserIdByPaddleCustomer(data.customer_id);
  if (!userId) return false;
  const existing = await repo.getSubscription(userId);
  // Paddle does not guarantee order. An older event must not undo a newer one (e.g. a late
  // "active" after "canceled").
  const occurred = notification.occurred_at ? new Date(notification.occurred_at) : null;
  if (existing && occurred && !Number.isNaN(occurred.getTime()) && occurred < existing.updatedAt) return false;
  const status = type === "transaction.completed" ? existing?.status ?? "active" : data.status ?? existing?.status ?? "active";
  const interval = data.billing_cycle?.interval === "year" ? "year" : data.billing_cycle?.interval === "month" ? "month" : existing?.interval ?? "month";
  const endRaw = data.current_billing_period?.ends_at;
  const currentPeriodEnd = endRaw ? new Date(endRaw) : existing?.currentPeriodEnd ?? null;
  const subscription: Subscription = {
    userId,
    plan: (env && planForPrice(env, data.items?.[0]?.price?.id ?? data.items?.[0]?.price_id)) ?? (existing && existing.plan !== "free" ? existing.plan : "plus"),
    status,
    interval,
    paddleCustomerId: data.customer_id ?? existing?.paddleCustomerId ?? null,
    paddleSubscriptionId: (type.startsWith("subscription.") ? data.id : data.subscription_id) ?? existing?.paddleSubscriptionId ?? null,
    currentPeriodEnd,
    updatedAt: occurred && !Number.isNaN(occurred.getTime()) ? occurred : now,
  };
  await repo.upsertSubscription(subscription);
  return true;
}

export type CancelResult = "canceled" | "skipped" | "failed";

/**
 * Cancels a subscription immediately, used before an account is erased so nobody is
 * billed for a deleted account. Without an API key (tests, local) there is nothing to
 * cancel. Live hosts stay refused like the rest of this sandbox-only build.
 */
export async function cancelSubscription(env: Env, subscriptionId: string | null): Promise<CancelResult> {
  if (!subscriptionId) return "skipped";
  if (!env.PADDLE_API_KEY) return "skipped";
  if (!isSandboxPaddle(env)) return "failed";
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

export type RefundResult =
  | { ok: true; adjustmentId: string | null; transactionId: string; status: string | null }
  | { ok: false; reason: "no_subscription" | "not_configured" | "live_refused" | "no_transaction" | "failed" };

/**
 * Asks Paddle to refund the latest completed payment of a subscription in full.
 * Paddle may hold the refund for its own approval; the returned status says so.
 * Sandbox only, like the rest of this build.
 */
export async function refundLatest(env: Env, subscriptionId: string | null, reason: string): Promise<RefundResult> {
  if (!subscriptionId) return { ok: false, reason: "no_subscription" };
  if (!env.PADDLE_API_KEY) return { ok: false, reason: "not_configured" };
  if (!isSandboxPaddle(env)) return { ok: false, reason: "live_refused" };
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
