import type { AppConfig } from "./config";
import type { Env, Repo, Subscription } from "./types";

export interface CheckoutResult {
  url: string | null;
  stub: boolean;
  unpriced: boolean;
  misconfigured: boolean;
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
): Promise<CheckoutResult> {
  if (interval === "year" && config.plans.paid.yearlyPriceCents == null) {
    return { url: null, stub: false, unpriced: true, misconfigured: false };
  }
  if (!isSandboxPaddle(env)) {
    return { url: null, stub: false, unpriced: false, misconfigured: true };
  }
  const priceId = interval === "year" ? env.PADDLE_PRICE_YEARLY : env.PADDLE_PRICE_MONTHLY;
  if (!env.PADDLE_API_KEY || !priceId) {
    return { url: null, stub: true, unpriced: false, misconfigured: false };
  }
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
  if (!response.ok) {
    return { url: null, stub: false, unpriced: false, misconfigured: true };
  }
  const payload = (await response.json()) as { data?: { checkout?: { url?: string } } };
  const url = payload.data?.checkout?.url ?? null;
  return { url, stub: false, unpriced: false, misconfigured: url == null };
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
}

export interface PaddleNotification {
  event_id?: string;
  event_type?: string;
  occurred_at?: string;
  data?: PaddleData;
}

export async function applyPaddleNotification(repo: Repo, notification: PaddleNotification, now: Date): Promise<boolean> {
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
    plan: "paid",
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
