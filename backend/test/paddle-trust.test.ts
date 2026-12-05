// Ronda 2, A2: a verified Paddle event may only grant a plan for one of our own subscription prices.
import { describe, expect, it } from "vitest";
import { effectivePlan } from "../src/app";
import { loadConfig } from "../src/config";
import { MemoryRepo } from "../src/db/memory";
import { applyPaddleNotification, type PaddleNotification } from "../src/paddle";
import type { Env, Subscription } from "../src/types";

const env = {
  PADDLE_PRICE_MONTHLY: "pri_plus_m",
  PADDLE_PRICE_YEARLY: "pri_plus_y",
  PADDLE_PRICE_PRO_MONTHLY: "pri_pro_m",
} as unknown as Env;
const now = new Date("2026-12-05T10:00:00Z");

async function freshRepo(): Promise<MemoryRepo> {
  const repo = new MemoryRepo();
  await repo.insertUser({ id: "u1", email: "u1@example.com", displayName: null, createdAt: now });
  return repo;
}

function event(type: string, data: Record<string, unknown>, at = now): PaddleNotification {
  return { event_id: `evt_${Math.random()}`, event_type: type, occurred_at: at.toISOString(), data: { custom_data: { user_id: "u1" }, ...data } };
}

const later = (minutes: number) => new Date(now.getTime() + minutes * 60_000);

describe("Paddle webhook trust (ronda 2, A2)", () => {
  it("never grants a plan from a completed transaction, whatever it bought", async () => {
    const repo = await freshRepo();
    for (const price of ["pri_some_other_product", "pri_plus_m"]) {
      const applied = await applyPaddleNotification(repo, event("transaction.completed", { id: `txn_${price}`, customer_id: "ctm_1", items: [{ price: { id: price } }] }), now, env);
      expect(applied).toBe(false);
    }
    expect(await repo.getSubscription("u1")).toBeNull();
  });

  it("refuses a subscription for a price that is not one of ours", async () => {
    const repo = await freshRepo();
    const applied = await applyPaddleNotification(repo, event("subscription.activated", { id: "sub_x", status: "active", customer_id: "ctm_1", items: [{ price: { id: "pri_some_other_product" } }] }), now, env);
    expect(applied).toBe(false);
    expect(await repo.getSubscription("u1")).toBeNull();
  });

  it("refuses a subscription event without any price for a subscription the account does not have", async () => {
    const repo = await freshRepo();
    expect(await applyPaddleNotification(repo, event("subscription.activated", { id: "sub_x", status: "active", customer_id: "ctm_1" }), now, env)).toBe(false);
    expect(await repo.getSubscription("u1")).toBeNull();
  });

  it("grants Plus or Pro from our own prices and keeps the plan on a later status-only update", async () => {
    const repo = await freshRepo();
    expect(await applyPaddleNotification(repo, event("subscription.activated", { id: "sub_1", status: "active", customer_id: "ctm_1", items: [{ price: { id: "pri_plus_y" } }] }), now, env)).toBe(true);
    expect(await repo.getSubscription("u1")).toMatchObject({ plan: "plus", status: "active", paddleSubscriptionId: "sub_1", paddleCustomerId: "ctm_1" });
    expect(await applyPaddleNotification(repo, event("subscription.updated", { id: "sub_1", status: "active", customer_id: "ctm_1", items: [{ price: { id: "pri_pro_m" } }] }, later(1)), now, env)).toBe(true);
    expect((await repo.getSubscription("u1"))?.plan).toBe("pro");
    expect(await applyPaddleNotification(repo, event("subscription.canceled", { id: "sub_1", status: "canceled", customer_id: "ctm_1" }, later(2)), now, env)).toBe(true);
    expect(await repo.getSubscription("u1")).toMatchObject({ plan: "pro", status: "canceled" });
    // A price-less event for some other subscription id still does not touch the account.
    expect(await applyPaddleNotification(repo, event("subscription.updated", { id: "sub_other", status: "active", customer_id: "ctm_1" }, later(3)), now, env)).toBe(false);
    expect((await repo.getSubscription("u1"))?.status).toBe("canceled");
  });

  it("refuses an event from a different Paddle customer than the one on file", async () => {
    const repo = await freshRepo();
    await applyPaddleNotification(repo, event("subscription.activated", { id: "sub_1", status: "active", customer_id: "ctm_1", items: [{ price: { id: "pri_plus_m" } }] }), now, env);
    const applied = await applyPaddleNotification(repo, event("subscription.updated", { id: "sub_2", status: "active", customer_id: "ctm_stranger", items: [{ price: { id: "pri_pro_m" } }] }, later(1)), now, env);
    expect(applied).toBe(false);
    expect(await repo.getSubscription("u1")).toMatchObject({ plan: "plus", paddleCustomerId: "ctm_1", paddleSubscriptionId: "sub_1" });
  });

  it("counts an active row without a Paddle subscription id as paid only while its period runs", () => {
    const plans = loadConfig({} as Env).plans;
    const row = (patch: Partial<Subscription>): Subscription => ({
      userId: "u1", plan: "plus", status: "active", interval: "month", paddleCustomerId: null, paddleSubscriptionId: null, currentPeriodEnd: null, updatedAt: now, ...patch,
    });
    expect(effectivePlan(row({}), plans, now).id).toBe("free");
    expect(effectivePlan(row({ currentPeriodEnd: later(60) }), plans, now).id).toBe("plus");
    expect(effectivePlan(row({ paddleSubscriptionId: "sub_1" }), plans, now).id).toBe("plus");
    expect(effectivePlan(row({ status: "comped", plan: "pro", currentPeriodEnd: later(60) }), plans, now).id).toBe("pro");
    expect(effectivePlan(row({ status: "comped", currentPeriodEnd: later(-60) }), plans, now).id).toBe("free");
  });
});
