import type { Context, Hono } from "hono";
import { effectivePlan } from "./app";
import { loadConfig, type PlanConfig } from "./config";
import { iso, randomId } from "./crypto";
import { notifyAdmins } from "./alerts";
import { cancelSubscription, createPaddleDiscount, refundLatest, setPaddleDiscountActive } from "./paddle";
import { normalizeCode } from "./growth";
import { postGate, readFlags, writeFlags } from "./gate";
import { alert, emailDomain, log } from "./log";
import { spendGateName } from "./proxy";
import type { AdminAction, AdminBreakdownRow, AdminUsageRow, Env, PlanId, PromoStats, Repo, Subscription, User } from "./types";

type Ctx = Context<{ Bindings: Env }>;
type Opened = { repo: Repo; user: User; userId: string; deviceId: string | null; webSessionStartedAt?: Date | null };

/** How long a site sign-in may run the admin panel. The session itself lasts 30 days for the student pages. */
export const ADMIN_SESSION_MAX_MS = 12 * 60 * 60 * 1000;

/** Whether a site session started recently enough to refund, erase accounts or pause the service. */
export function adminSessionFresh(startedAt: Date | null | undefined, now: Date): boolean {
  if (!startedAt || Number.isNaN(startedAt.getTime())) return false;
  const age = now.getTime() - startedAt.getTime();
  return age >= 0 && age <= ADMIN_SESSION_MAX_MS;
}

interface Helpers {
  openAccount: (c: Ctx) => Promise<Opened | Response>;
  fail: (c: Ctx, status: number, code: string, message: string) => Response;
  readJson: (c: Ctx) => Promise<Record<string, unknown>>;
}

const DAY_MS = 24 * 60 * 60 * 1000;
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const PLAN_IDS: PlanId[] = ["free", "plus", "pro"];

export function adminEmails(env: Env): Set<string> {
  return new Set(
    (env.ADMIN_EMAILS ?? "")
      .split(",")
      .map((email) => email.trim().toLowerCase())
      .filter(Boolean),
  );
}

function num(value: string | undefined, fallback: number): number {
  if (value == null || value.trim() === "") return fallback;
  const parsed = Number(value);
  return Number.isFinite(parsed) && parsed >= 0 ? parsed : fallback;
}

export interface MoneyAssumptions {
  vatRate: number;
  feePercent: number;
  feeFixedCents: number;
  usdToEur: number;
}

export function moneyAssumptions(env: Env): MoneyAssumptions {
  return {
    vatRate: num(env.ADMIN_VAT_RATE, 0.23),
    feePercent: num(env.ADMIN_PADDLE_FEE_PERCENT, 5),
    feeFixedCents: num(env.ADMIN_PADDLE_FEE_FIXED_CENTS, 50),
    usdToEur: num(env.ADMIN_USD_TO_EUR, 0.86),
  };
}

/**
 * What one subscription brings in per month, in EUR cents. EUR prices include VAT;
 * net removes VAT and Paddle's fee (charged once per payment, so a yearly fee is spread over 12).
 * The currency each customer paid in is not stored yet, so every subscription counts at the EUR price.
 */
export function monthlyRevenue(plan: PlanConfig, interval: Subscription["interval"], money: MoneyAssumptions): { grossCents: number; netCents: number } {
  const yearly = interval === "year" && plan.prices.EUR.year != null;
  const charge = yearly ? (plan.prices.EUR.year as number) : plan.prices.EUR.month;
  const months = yearly ? 12 : 1;
  const fee = (charge * money.feePercent) / 100 + money.feeFixedCents;
  const net = charge / (1 + money.vatRate) - fee;
  return { grossCents: Math.round(charge / months), netCents: Math.round(net / months) };
}

function utcDay(at: Date): string {
  return at.toISOString().slice(0, 10);
}

function dayList(now: Date, days: number): string[] {
  const out: string[] = [];
  for (let i = days - 1; i >= 0; i -= 1) out.push(utcDay(new Date(now.getTime() - i * DAY_MS)));
  return out;
}

function windowStart(now: Date, days: number): Date {
  const today = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
  return new Date(today - (days - 1) * DAY_MS);
}

export interface DashboardInput {
  now: Date;
  days: number;
  totalUsers: number;
  signups: Array<{ day: string; count: number }>;
  /** Rows inside the window. */
  usage: AdminUsageRow[];
  /** Rows since the 1st of this month (UTC): month-to-date cost and caps. */
  monthUsage: AdminUsageRow[];
  subscriptions: Subscription[];
  plans: Record<PlanId, PlanConfig>;
  money: MoneyAssumptions;
}

/** Pure: everything the dashboard shows, from rows already grouped by the database. */
export function buildDashboard(input: DashboardInput) {
  const { now, days, usage, subscriptions, plans, money } = input;
  const dayKeys = dayList(now, days);
  const today = dayKeys[dayKeys.length - 1];
  const last7 = new Set(dayKeys.slice(-7));

  const subByUser = new Map(subscriptions.map((sub) => [sub.userId, sub]));
  const planOf = (userId: string): PlanId => effectivePlan(subByUser.get(userId) ?? null, plans, now).id;

  // Users and signups
  const signupsByDay = new Map(input.signups.map((row) => [row.day, row.count]));
  const signups = dayKeys.map((day) => ({ day, count: signupsByDay.get(day) ?? 0 }));
  const new7d = signups.filter((row) => last7.has(row.day)).reduce((sum, row) => sum + row.count, 0);
  const newInWindow = signups.reduce((sum, row) => sum + row.count, 0);

  // Activity: a user is active on a day when they made at least one model call.
  const activeByDay = new Map<string, Set<string>>();
  const requestsByDay = new Map<string, { chat: number; speech: number; costUsdMicros: number }>();
  const activeInWindow = new Set<string>();
  const active7 = new Set<string>();
  const byModel = new Map<string, { model: string; kind: string; requests: number; costUsdMicros: number; users: Set<string> }>();
  const costByUserWindow = new Map<string, number>();
  const costByUserMonth = new Map<string, number>();
  const requestsByUserMonth = new Map<string, number>();
  let totalCost = 0;
  let monthCost = 0;
  let totalRequests = 0;
  for (const row of usage) {
    const set = activeByDay.get(row.day) ?? new Set<string>();
    set.add(row.userId);
    activeByDay.set(row.day, set);
    activeInWindow.add(row.userId);
    if (last7.has(row.day)) active7.add(row.userId);
    const perDay = requestsByDay.get(row.day) ?? { chat: 0, speech: 0, costUsdMicros: 0 };
    if (row.kind === "speech") perDay.speech += row.requests;
    else perDay.chat += row.requests;
    perDay.costUsdMicros += row.costUsdMicros;
    requestsByDay.set(row.day, perDay);
    const modelKey = `${row.kind}|${row.model}`;
    const model = byModel.get(modelKey) ?? { model: row.model, kind: row.kind, requests: 0, costUsdMicros: 0, users: new Set<string>() };
    model.requests += row.requests;
    model.costUsdMicros += row.costUsdMicros;
    model.users.add(row.userId);
    byModel.set(modelKey, model);
    costByUserWindow.set(row.userId, (costByUserWindow.get(row.userId) ?? 0) + row.costUsdMicros);
    totalCost += row.costUsdMicros;
    totalRequests += row.requests;
  }
  for (const row of input.monthUsage) {
    costByUserMonth.set(row.userId, (costByUserMonth.get(row.userId) ?? 0) + row.costUsdMicros);
    requestsByUserMonth.set(row.userId, (requestsByUserMonth.get(row.userId) ?? 0) + row.requests);
    monthCost += row.costUsdMicros;
  }
  const byDay = dayKeys.map((day) => {
    const perDay = requestsByDay.get(day) ?? { chat: 0, speech: 0, costUsdMicros: 0 };
    return { day, activeUsers: activeByDay.get(day)?.size ?? 0, chatRequests: perDay.chat, speechRequests: perDay.speech, costUsdMicros: perDay.costUsdMicros };
  });

  // Subscriptions and revenue
  const paying: Record<PlanId, number> = { free: 0, plus: 0, pro: 0 };
  const byStatus: Record<string, number> = {};
  const comped: Record<PlanId, number> = { free: 0, plus: 0, pro: 0 };
  const netByPlan: Record<PlanId, number> = { free: 0, plus: 0, pro: 0 };
  let mrrGross = 0;
  let mrrNet = 0;
  let canceledInWindow = 0;
  let canceled7d = 0;
  const since = windowStart(now, days).getTime();
  const since7 = windowStart(now, 7).getTime();
  for (const sub of subscriptions) {
    byStatus[sub.status] = (byStatus[sub.status] ?? 0) + 1;
    if (sub.status === "canceled" && sub.updatedAt.getTime() >= since) canceledInWindow += 1;
    if (sub.status === "canceled" && sub.updatedAt.getTime() >= since7) canceled7d += 1;
    const plan = effectivePlan(sub, plans, now);
    if (plan.id === "free") continue;
    // Free months given from the panel: a paid plan, but nobody pays for it.
    if (sub.status === "comped") {
      comped[plan.id] += 1;
      continue;
    }
    paying[plan.id] += 1;
    // A canceled plan still running to the end of its period is paid for, but won't renew: not recurring.
    if (sub.status !== "active" && sub.status !== "trialing" && sub.status !== "past_due") continue;
    const revenue = monthlyRevenue(plan, sub.interval, money);
    mrrGross += revenue.grossCents;
    mrrNet += revenue.netCents;
    netByPlan[plan.id] += revenue.netCents;
  }
  const payingTotal = paying.plus + paying.pro;

  // Margin per plan: what the plan's users cost over the window, scaled to 30 days, against what they pay.
  const scale = 30 / days;
  const usersByPlan: Record<PlanId, number> = { free: 0, plus: 0, pro: 0 };
  const costByPlan: Record<PlanId, number> = { free: 0, plus: 0, pro: 0 };
  for (const [userId, cost] of costByUserWindow) {
    const plan = planOf(userId);
    usersByPlan[plan] += 1;
    costByPlan[plan] += cost;
  }
  const byPlan = PLAN_IDS.map((id) => {
    // Free months count as members: they cost money and pay nothing, which is the real margin.
    const members = id === "free" ? usersByPlan.free : paying[id] + comped[id];
    const cost30Usd = costByPlan[id] * scale;
    const costPerUserUsd = members > 0 ? cost30Usd / members : 0;
    const costPerUserEurCents = Math.round((costPerUserUsd / 10_000) * money.usdToEur);
    const listPrice = monthlyRevenue(plans[id], "month", money);
    const netPerUser = id === "free" ? 0 : members > 0 ? Math.round(netByPlan[id] / members) : listPrice.netCents;
    const marginCents = netPerUser - costPerUserEurCents;
    return {
      plan: id,
      members,
      activeUsers: usersByPlan[id],
      costUsdMicros: costByPlan[id],
      cost30dPerUserUsdMicros: Math.round(costPerUserUsd),
      cost30dPerUserEurCents: costPerUserEurCents,
      priceGrossCents: listPrice.grossCents,
      netPerUserCents: netPerUser,
      marginPerUserCents: id === "free" ? -costPerUserEurCents : marginCents,
      marginPercent: id === "free" || netPerUser <= 0 ? null : Math.round((marginCents / netPerUser) * 1000) / 10,
      monthlyCapUsdMicros: plans[id].monthlyCostLimitUsdMicros,
    };
  });

  // Who is closest to their monthly cap this calendar month.
  const topUsers = [...costByUserMonth]
    .map(([userId, cost]) => {
      const plan = effectivePlan(subByUser.get(userId) ?? null, plans, now);
      const cap = plan.monthlyCostLimitUsdMicros;
      return {
        userId,
        plan: plan.id,
        monthCostUsdMicros: cost,
        monthRequests: requestsByUserMonth.get(userId) ?? 0,
        monthCapUsdMicros: cap,
        capPercent: cap > 0 ? Math.round((cost / cap) * 1000) / 10 : null,
      };
    })
    .sort((a, b) => (b.capPercent ?? 0) - (a.capPercent ?? 0) || b.monthCostUsdMicros - a.monthCostUsdMicros)
    .slice(0, 25);

  return {
    generatedAt: iso(now),
    windowDays: days,
    users: { total: input.totalUsers, new7d, newInWindow, signups },
    activity: {
      dau: activeByDay.get(today)?.size ?? 0,
      wau: active7.size,
      activeInWindow: activeInWindow.size,
      requestsInWindow: totalRequests,
      byDay,
    },
    subscriptions: {
      paying,
      payingTotal,
      comped: comped.plus + comped.pro,
      byStatus,
      conversionPercent: input.totalUsers > 0 ? Math.round((payingTotal / input.totalUsers) * 1000) / 10 : 0,
      canceledInWindow,
      canceled7d,
      pastDue: byStatus.past_due ?? 0,
    },
    revenue: { currency: "EUR", mrrGrossCents: mrrGross, mrrNetCents: mrrNet, assumptions: money },
    costs: {
      windowCostUsdMicros: totalCost,
      monthCostUsdMicros: monthCost,
      byPlan,
      byModel: [...byModel.values()]
        .map(({ users, ...rest }) => ({ ...rest, users: users.size }))
        .sort((a, b) => b.costUsdMicros - a.costUsdMicros),
      topUsers,
    },
  };
}

export type Dashboard = ReturnType<typeof buildDashboard>;

/**
 * The admin panel's API. Only a browser session (cookie, so CSRF applies to writes) whose
 * email is in ADMIN_EMAILS gets through; everyone else gets the same 404 as an unknown route.
 */
export function registerAdminRoutes(app: Hono<{ Bindings: Env }>, h: Helpers): void {
  const openAdmin = async (c: Ctx): Promise<Opened | Response> => {
    const allowed = adminEmails(c.env);
    if (allowed.size === 0) return c.notFound();
    const opened = await h.openAccount(c);
    if (opened instanceof Response) return opened.status === 401 ? c.notFound() : opened;
    // Bearer tokens (the Mac app) never open the panel: only the site's cookie session does.
    if (opened.deviceId !== null || !allowed.has(opened.user.email.toLowerCase())) return c.notFound();
    // An admin signs in again every 12 hours; the panel shows its "sign in" link on a 401.
    if (!adminSessionFresh(opened.webSessionStartedAt, new Date())) return h.fail(c, 401, "unauthorized", "Sign in again.");
    c.header("cache-control", "no-store");
    c.header("x-robots-tag", "noindex");
    return opened;
  };

  app.get("/v1/admin/me", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    return c.json({ email: admin.user.email });
  });

  app.get("/v1/admin/dashboard", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const days = Math.min(90, Math.max(7, Math.round(Number(c.req.query("days") ?? "30")) || 30));
    const now = new Date();
    const since = windowStart(now, days);
    const monthStart = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1));
    const usageSince = monthStart < since ? monthStart : since;
    const repo = admin.repo;
    const [totalUsers, signups, usage, subscriptions, breakdownRows, errorRows] = await Promise.all([
      repo.adminCountUsers(),
      repo.adminSignupsSince(since),
      repo.adminUsageSince(usageSince),
      repo.adminListSubscriptions(),
      repo.adminUsageBreakdown(since),
      repo.adminErrorsSince(since),
    ]);
    const config = loadConfig(c.env);
    const sinceDay = utcDay(since);
    const monthDay = utcDay(monthStart);
    const dashboard = buildDashboard({
      now,
      days,
      totalUsers,
      signups,
      usage: usage.filter((row) => row.day >= sinceDay),
      monthUsage: usage.filter((row) => row.day >= monthDay),
      subscriptions,
      plans: config.plans,
      money: moneyAssumptions(c.env),
    });
    const people = await repo.adminUsersByIds(dashboard.costs.topUsers.map((row) => row.userId));
    const emailOf = new Map(people.map((person) => [person.id, person.email]));
    const spend = await postGate(c.env, spendGateName(now), "/spend", { deltaMicros: 0, capMicros: config.spendKillMicros });
    log("admin.dashboard", { userId: admin.userId, days });
    return c.json({
      ...dashboard,
      costs: {
        ...dashboard.costs,
        topUsers: dashboard.costs.topUsers.map((row) => ({ ...row, email: emailOf.get(row.userId) ?? null })),
        spendGuard: { monthTotalUsdMicros: spend.totalMicros ?? 0, capUsdMicros: config.spendKillMicros },
      },
      usage: buildUsageBreakdown(breakdownRows, errorRows, dashboard.costs.byModel, dashboard.activity.byDay.map((d) => d.day)),
    });
  });

  app.get("/v1/admin/users", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const query = (c.req.query("q") ?? "").slice(0, 254);
    const now = new Date();
    const config = loadConfig(c.env);
    const [found, subscriptions] = await Promise.all([admin.repo.adminSearchUsers(query, 50), admin.repo.adminListSubscriptions()]);
    const subByUser = new Map(subscriptions.map((sub) => [sub.userId, sub]));
    return c.json({
      users: found.map((user) => {
        const sub = subByUser.get(user.id) ?? null;
        return {
          id: user.id,
          email: user.email,
          name: user.displayName,
          createdAt: iso(user.createdAt),
          plan: effectivePlan(sub, config.plans, now).id,
          status: sub?.status ?? null,
        };
      }),
    });
  });

  app.get("/v1/admin/users/:id", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const repo = admin.repo;
    const user = await repo.findUserById(c.req.param("id"));
    if (!user) return h.fail(c, 404, "not_found", "No account with that id.");
    const now = new Date();
    const config = loadConfig(c.env);
    const [sub, totals, devices, recent, actions] = await Promise.all([
      repo.getSubscription(user.id),
      repo.usageTotals(user.id, now),
      repo.listDevices(user.id),
      repo.adminRecentUsage(user.id, 50),
      repo.adminListActions(user.id, 20),
    ]);
    const plan = effectivePlan(sub, config.plans, now);
    log("admin.user_viewed", { userId: admin.userId, viewed: user.id });
    return c.json({
      user: { id: user.id, email: user.email, name: user.displayName, createdAt: iso(user.createdAt) },
      plan: plan.id,
      subscription: sub
        ? {
            plan: sub.plan,
            status: sub.status,
            interval: sub.interval,
            currentPeriodEnd: sub.currentPeriodEnd ? iso(sub.currentPeriodEnd) : null,
            updatedAt: iso(sub.updatedAt),
            paddleCustomerId: sub.paddleCustomerId,
            paddleSubscriptionId: sub.paddleSubscriptionId,
          }
        : null,
      usage: {
        ...totals,
        limits: {
          dailyCostMicros: plan.dailyCostLimitUsdMicros,
          weeklyCostMicros: plan.weeklyCostLimitUsdMicros,
          monthlyCostMicros: plan.monthlyCostLimitUsdMicros,
        },
      },
      devices: devices.map((d) => ({ id: d.id, name: d.name, createdAt: iso(d.createdAt), lastSeenAt: iso(d.lastSeenAt), revoked: !!d.revokedAt })),
      recent: recent.map((row) => ({
        at: iso(row.createdAt),
        kind: row.kind,
        model: row.model,
        promptTokens: row.promptTokens,
        completionTokens: row.completionTokens,
        costUsdMicros: row.costUsdMicros,
      })),
      actions: actions.map(publicAction),
      paidSubscription: hasPaidSubscription(sub),
    });
  });

  const publicCode = (s: PromoStats) => ({
    code: s.code,
    label: s.label,
    percent: s.percent,
    months: s.months,
    active: s.active,
    inPaddle: !!s.paddleDiscountId,
    createdAt: iso(s.createdAt),
    signups: s.signups,
    customers: s.customers,
    payments: s.payments,
    revenue: s.revenue,
  });

  const record = (repo: Repo, adminId: string, targetUserId: string | null, action: string, detail: Record<string, unknown>) =>
    repo.adminRecordAction({ id: randomId(), adminUserId: adminId, targetUserId, action, detail, createdAt: new Date() });

  const openTarget = async (c: Ctx) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const target = await admin.repo.findUserById(c.req.param("id") ?? "");
    if (!target) return h.fail(c, 404, "not_found", "No account with that id.");
    return { admin, target };
  };

  // Free months: a "comped" subscription that runs to a date. Refused while Paddle bills the
  // account, so nobody pays for months they were given.
  app.post("/v1/admin/users/:id/comp", async (c) => {
    const opened = await openTarget(c);
    if (opened instanceof Response) return opened;
    const { admin, target } = opened;
    const body = await h.readJson(c);
    const plan = body.plan === "pro" ? "pro" : body.plan === "plus" ? "plus" : null;
    const months = typeof body.months === "number" && Number.isInteger(body.months) ? body.months : 0;
    if (!plan || months < 1 || months > 12) return h.fail(c, 400, "bad_request", "Choose Plus or Pro and 1 to 12 months.");
    const now = new Date();
    const sub = await admin.repo.getSubscription(target.id);
    if (hasPaidSubscription(sub)) return h.fail(c, 409, "paid_subscription", "This account pays through Paddle. Give time in Paddle instead.");
    // Months stack on top of free time that is still running on the same plan.
    const running = sub && sub.status === "comped" && sub.plan === plan && sub.currentPeriodEnd && sub.currentPeriodEnd > now;
    const from = running ? (sub.currentPeriodEnd as Date) : now;
    const until = addUtcMonths(from, months);
    await admin.repo.upsertSubscription({
      userId: target.id,
      plan,
      status: "comped",
      interval: null,
      paddleCustomerId: sub?.paddleCustomerId ?? null,
      paddleSubscriptionId: sub?.paddleSubscriptionId ?? null,
      currentPeriodEnd: until,
      updatedAt: now,
    });
    await record(admin.repo, admin.userId, target.id, "comp", { plan, months, until: iso(until) });
    log("admin.comp", { userId: admin.userId, target: target.id, plan, months });
    return c.json({ ok: true, plan, until: iso(until) });
  });

  // Ends free time now. Paddle-billed plans are left alone.
  app.post("/v1/admin/users/:id/comp/end", async (c) => {
    const opened = await openTarget(c);
    if (opened instanceof Response) return opened;
    const { admin, target } = opened;
    const sub = await admin.repo.getSubscription(target.id);
    if (!sub || sub.status !== "comped") return h.fail(c, 409, "not_comped", "This account has no free time running.");
    const now = new Date();
    await admin.repo.upsertSubscription({ ...sub, status: "canceled", currentPeriodEnd: now, updatedAt: now });
    await record(admin.repo, admin.userId, target.id, "comp_end", {});
    return c.json({ ok: true });
  });

  app.post("/v1/admin/users/:id/reset-quota", async (c) => {
    const opened = await openTarget(c);
    if (opened instanceof Response) return opened;
    const { admin, target } = opened;
    const now = new Date();
    await admin.repo.setQuotaReset(target.id, now);
    await record(admin.repo, admin.userId, target.id, "reset_quota", {});
    log("admin.reset_quota", { userId: admin.userId, target: target.id });
    return c.json({ ok: true, usage: await admin.repo.usageTotals(target.id, now) });
  });

  app.post("/v1/admin/users/:id/refund", async (c) => {
    const opened = await openTarget(c);
    if (opened instanceof Response) return opened;
    const { admin, target } = opened;
    const body = await h.readJson(c);
    const reason = typeof body.reason === "string" && body.reason.trim() ? body.reason.trim().slice(0, 200) : "Refund requested by the customer";
    const sub = await admin.repo.getSubscription(target.id);
    const refund = await refundLatest(c.env, sub?.paddleSubscriptionId ?? null, reason);
    if (!refund.ok) {
      const status = refund.reason === "failed" ? 502 : 409;
      return h.fail(c, status, `refund_${refund.reason}`, refundMessage(refund.reason));
    }
    let canceled: string | null = null;
    if (body.cancel === true) canceled = await cancelSubscription(c.env, sub?.paddleSubscriptionId ?? null);
    await record(admin.repo, admin.userId, target.id, "refund", { transactionId: refund.transactionId, adjustmentId: refund.adjustmentId, status: refund.status, canceled });
    alert(c.env, "admin.refund", { userId: admin.userId, target: target.id, status: refund.status }, c.executionCtx);
    return c.json({ ...refund, canceled });
  });

  // GDPR erasure, the same path as the user's own "delete my account": cancel billing first,
  // and keep the account if Paddle can't confirm the cancel.
  app.post("/v1/admin/users/:id/delete", async (c) => {
    const opened = await openTarget(c);
    if (opened instanceof Response) return opened;
    const { admin, target } = opened;
    const body = await h.readJson(c);
    const confirm = typeof body.confirm === "string" ? body.confirm.trim().toLowerCase() : "";
    if (confirm !== target.email.toLowerCase()) return h.fail(c, 400, "confirm_email", "Type the account's email to confirm.");
    if (target.id === admin.userId) return h.fail(c, 409, "self", "Delete your own account from the account page.");
    const sub = await admin.repo.getSubscription(target.id);
    const canceled = await cancelSubscription(c.env, sub?.paddleSubscriptionId ?? null);
    if (canceled === "failed") return h.fail(c, 502, "cancel_failed", "Paddle didn't confirm the cancel. Nothing was deleted.");
    await admin.repo.deleteAccount(target.id);
    // The audit row keeps the id and the email's domain, never the address.
    await record(admin.repo, admin.userId, target.id, "delete_account", { domain: emailDomain(target.email), canceled });
    alert(c.env, "admin.account_deleted", { userId: admin.userId, target: target.id }, c.executionCtx);
    return c.json({ ok: true, canceled });
  });

  app.get("/v1/admin/actions", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const actions = await admin.repo.adminListActions(null, 50);
    const ids = [...new Set(actions.flatMap((a) => [a.targetUserId, a.adminUserId]).filter((id): id is string => !!id))];
    const people = await admin.repo.adminUsersByIds(ids);
    const emailOf = new Map(people.map((p) => [p.id, p.email]));
    return c.json({
      actions: actions.map((a) => ({
        ...publicAction(a),
        targetEmail: a.targetUserId ? emailOf.get(a.targetUserId) ?? null : null,
        adminEmail: a.adminUserId ? emailOf.get(a.adminUserId) ?? null : null,
      })),
    });
  });

  app.get("/v1/admin/growth", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const now = new Date();
    const since = windowStart(now, 30);
    const [waitlist, feedback, codes] = await Promise.all([admin.repo.adminWaitlist(since, 100), admin.repo.adminListFeedback(100), admin.repo.adminPromoStats()]);
    const byDay = new Map(waitlist.byDay.map((row) => [row.day, row.count]));
    const rated = feedback.filter((f) => f.rating != null);
    return c.json({
      waitlist: {
        total: waitlist.total,
        last30d: waitlist.byDay.reduce((sum, row) => sum + row.count, 0),
        byDay: dayList(now, 30).map((day) => ({ day, count: byDay.get(day) ?? 0 })),
        latest: waitlist.latest.map((row) => ({ email: row.email, source: row.source, locale: row.locale, at: iso(row.createdAt) })),
      },
      feedback: {
        averageRating: rated.length ? Math.round((rated.reduce((sum, f) => sum + (f.rating ?? 0), 0) / rated.length) * 10) / 10 : null,
        latest: feedback.map((f) => ({ id: f.id, userId: f.userId, email: f.email, message: f.message, rating: f.rating, context: f.context, at: iso(f.createdAt) })),
      },
      codes: codes.map(publicCode),
      paddleConnected: !!c.env.PADDLE_API_KEY,
    });
  });

  app.get("/v1/admin/reports", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const { open, reports } = await admin.repo.adminListReports(c.req.query("resolved") === "1", 100);
    return c.json({
      open,
      reports: reports.map(({ createdAt, resolvedAt, ...report }) => ({ ...report, at: iso(createdAt), resolvedAt: resolvedAt ? iso(resolvedAt) : null })),
    });
  });

  app.post("/v1/admin/reports/:id/resolved", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const id = c.req.param("id");
    const body = await h.readJson(c);
    if (typeof body.resolved !== "boolean") return h.fail(c, 400, "bad_request", "Say whether it is resolved.");
    const found = UUID.test(id) && (await admin.repo.adminResolveReport(id, body.resolved ? new Date() : null));
    if (!found) return h.fail(c, 404, "not_found", "No report with that id.");
    return c.json({ ok: true });
  });

  // Influencer codes: a Paddle discount per code. Paddle is asked first, so a code never exists
  // here without its discount (except with no API key, in tests and local runs).
  app.post("/v1/admin/codes", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const body = await h.readJson(c);
    const code = normalizeCode(body.code);
    const label = typeof body.label === "string" ? body.label.trim().slice(0, 80) : "";
    const percent = typeof body.percent === "number" && Number.isInteger(body.percent) ? body.percent : 0;
    const months = body.months == null ? null : typeof body.months === "number" && Number.isInteger(body.months) ? body.months : 0;
    if (!code) return h.fail(c, 400, "bad_code", "Use 3 to 24 letters or digits.");
    if (!label) return h.fail(c, 400, "bad_request", "Say who the code is for.");
    if (percent < 1 || percent > 100) return h.fail(c, 400, "bad_request", "The discount goes from 1% to 100%.");
    if (months !== null && (months < 1 || months > 24)) return h.fail(c, 400, "bad_request", "Choose 1 to 24 months, or every payment.");
    if (await admin.repo.findPromoCode(code)) return h.fail(c, 409, "code_exists", "That code already exists.");
    const created = await createPaddleDiscount(c.env, { code, label, percent, months });
    if (!created.ok) return h.fail(c, 502, "paddle_failed", created.reason === "live_refused" ? "Live Paddle is refused in this build." : "Paddle refused the discount. The code may already exist there.");
    const row = { code, label, percent, months, paddleDiscountId: created.discountId, active: true, createdAt: new Date() };
    if ((await admin.repo.createPromoCode(row)) === "exists") return h.fail(c, 409, "code_exists", "That code already exists.");
    await record(admin.repo, admin.userId, null, "code.create", { code, label, percent, months, paddleDiscountId: created.discountId });
    log("admin.code_created", { code, percent, months, paddle: !!created.discountId });
    return c.json({ code: publicCode({ ...row, signups: 0, customers: 0, payments: 0, revenue: [] }) });
  });

  app.post("/v1/admin/codes/:code/active", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const body = await h.readJson(c);
    if (typeof body.active !== "boolean") return h.fail(c, 400, "bad_request", "Send active: true or false.");
    const code = normalizeCode(c.req.param("code"));
    const promo = code ? await admin.repo.findPromoCode(code) : null;
    if (!promo) return h.fail(c, 404, "not_found", "No code with that name.");
    if (!(await setPaddleDiscountActive(c.env, promo.paddleDiscountId, body.active))) return h.fail(c, 502, "paddle_failed", "Paddle didn't confirm the change.");
    await admin.repo.setPromoCodeActive(promo.code, body.active);
    await record(admin.repo, admin.userId, null, body.active ? "code.enable" : "code.disable", { code: promo.code });
    return c.json({ ok: true, active: body.active });
  });

  app.post("/v1/admin/alerts/test", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const sent = await notifyAdmins(c.env, "Email de teste", "Se estás a ler isto, os alertas de custo do painel de admin chegam a este endereço.");
    if (!sent) return h.fail(c, 503, "email_not_configured", "RESEND_API_KEY isn't set, or the email was refused.");
    return c.json({ ok: true });
  });

  app.get("/v1/admin/status", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const config = loadConfig(c.env);
    const now = new Date();
    const [flags, spend] = await Promise.all([
      readFlags(c.env, true),
      postGate(c.env, spendGateName(now), "/spend", { deltaMicros: 0, capMicros: config.spendKillMicros }),
    ]);
    return c.json({
      environment: c.env.ENVIRONMENT,
      maintenance: flags,
      envKillSwitch: config.spendKillSwitch,
      spendGuard: { monthTotalUsdMicros: spend.totalMicros ?? 0, capUsdMicros: config.spendKillMicros },
      alertsConfigured: !!c.env.ALERT_WEBHOOK_URL?.startsWith("https://"),
      emailAlerts: {
        configured: !!c.env.RESEND_API_KEY || c.env.ENVIRONMENT === "test",
        dailyCostMicros: alertNum(c.env.ALERT_DAILY_COST_MICROS, 20_000_000),
        hourlyCostMicros: alertNum(c.env.ALERT_HOURLY_COST_MICROS, 5_000_000),
      },
    });
  });

  app.post("/v1/admin/maintenance", async (c) => {
    const admin = await openAdmin(c);
    if (admin instanceof Response) return admin;
    const body = await h.readJson(c);
    if (typeof body.paused !== "boolean") return h.fail(c, 400, "bad_request", "Send paused: true or false.");
    const flags = await writeFlags(c.env, { paused: body.paused });
    alert(c.env, body.paused ? "admin.maintenance.on" : "admin.maintenance.off", { userId: admin.userId }, c.executionCtx);
    return c.json({ maintenance: flags });
  });
}

function alertNum(value: string | undefined, fallback: number): number {
  const parsed = Number(value);
  return value && Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

/** Paddle is billing this account right now. */
export function hasPaidSubscription(sub: Subscription | null): boolean {
  return !!sub?.paddleSubscriptionId && (sub.status === "active" || sub.status === "trialing" || sub.status === "past_due");
}

/** Same day of the month, clamped to the month's last day (31 Jan + 1 → 28/29 Feb). */
export function addUtcMonths(from: Date, months: number): Date {
  const target = new Date(Date.UTC(from.getUTCFullYear(), from.getUTCMonth() + months, 1, from.getUTCHours(), from.getUTCMinutes(), from.getUTCSeconds()));
  const lastDay = new Date(Date.UTC(target.getUTCFullYear(), target.getUTCMonth() + 1, 0)).getUTCDate();
  target.setUTCDate(Math.min(from.getUTCDate(), lastDay));
  return target;
}

function publicAction(a: AdminAction) {
  return { id: a.id, action: a.action, targetUserId: a.targetUserId, detail: a.detail, at: iso(a.createdAt) };
}

function refundMessage(reason: string): string {
  if (reason === "no_subscription") return "This account has no Paddle subscription to refund.";
  if (reason === "not_configured") return "PADDLE_API_KEY isn't set on this Worker.";
  if (reason === "live_refused") return "Refunds from the panel only run against the Paddle sandbox for now.";
  if (reason === "no_transaction") return "Paddle has no completed payment for this subscription.";
  return "Paddle didn't accept the refund. Try again or refund from the Paddle dashboard.";
}

type Bucket = { key: string; requests: number; costUsdMicros: number };

function bucket(rows: AdminBreakdownRow[], keyOf: (row: AdminBreakdownRow) => string | null): Bucket[] {
  const out = new Map<string, Bucket>();
  for (const row of rows) {
    const key = keyOf(row) ?? "unknown";
    const entry = out.get(key) ?? { key, requests: 0, costUsdMicros: 0 };
    entry.requests += row.requests;
    entry.costUsdMicros += row.costUsdMicros;
    out.set(key, entry);
  }
  return [...out.values()].sort((a, b) => b.requests - a.requests);
}

/**
 * Pure: usage split by subject, lesson step and solver route; prompt-cache share; model errors.
 * Rows from before these were recorded have no subject or step and show as "unknown".
 */
export function buildUsageBreakdown(
  rows: AdminBreakdownRow[],
  errors: Array<{ day: string; model: string; status: number; count: number }>,
  byModel: Array<{ model: string; kind: string; requests: number }>,
  days: string[],
) {
  const chat = rows.filter((row) => row.kind === "chat");
  const promptTokens = chat.reduce((sum, row) => sum + row.promptTokens, 0);
  const cachedTokens = chat.reduce((sum, row) => sum + row.cachedTokens, 0);
  const errorsByModel = new Map<string, number>();
  const errorsByStatus = new Map<number, number>();
  const errorsByDay = new Map<string, number>();
  for (const row of errors) {
    errorsByModel.set(row.model, (errorsByModel.get(row.model) ?? 0) + row.count);
    errorsByStatus.set(row.status, (errorsByStatus.get(row.status) ?? 0) + row.count);
    errorsByDay.set(row.day, (errorsByDay.get(row.day) ?? 0) + row.count);
  }
  const requestsByModel = new Map<string, number>();
  for (const row of byModel) requestsByModel.set(row.model, (requestsByModel.get(row.model) ?? 0) + row.requests);
  const totalErrors = [...errorsByModel.values()].reduce((a, b) => a + b, 0);
  const totalRequests = rows.reduce((sum, row) => sum + row.requests, 0);
  const rate = (failed: number, ok: number) => (failed + ok > 0 ? Math.round((failed / (failed + ok)) * 1000) / 10 : 0);
  return {
    byArea: bucket(chat, (row) => row.area),
    byStep: bucket(chat, (row) => row.step),
    byRoute: bucket(chat, (row) => row.route),
    cache: {
      promptTokens,
      cachedTokens,
      hitPercent: promptTokens > 0 ? Math.round((cachedTokens / promptTokens) * 1000) / 10 : null,
    },
    errors: {
      total: totalErrors,
      ratePercent: rate(totalErrors, totalRequests),
      byModel: [...errorsByModel]
        .map(([model, count]) => ({ model, errors: count, ratePercent: rate(count, requestsByModel.get(model) ?? 0) }))
        .sort((a, b) => b.errors - a.errors),
      byStatus: [...errorsByStatus].map(([status, count]) => ({ status, count })).sort((a, b) => b.count - a.count),
      byDay: days.map((day) => ({ day, count: errorsByDay.get(day) ?? 0 })),
    },
  };
}
