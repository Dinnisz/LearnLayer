import type { Context, Hono } from "hono";
import { effectivePlan } from "./app";
import { loadConfig, type PlanConfig } from "./config";
import { iso } from "./crypto";
import { postGate, readFlags, writeFlags } from "./gate";
import { alert, log } from "./log";
import { spendGateName } from "./proxy";
import type { AdminUsageRow, Env, PlanId, Repo, Subscription, User } from "./types";

type Ctx = Context<{ Bindings: Env }>;
type Opened = { repo: Repo; user: User; userId: string; deviceId: string | null };

interface Helpers {
  openAccount: (c: Ctx) => Promise<Opened | Response>;
  fail: (c: Ctx, status: number, code: string, message: string) => Response;
  readJson: (c: Ctx) => Promise<Record<string, unknown>>;
}

const DAY_MS = 24 * 60 * 60 * 1000;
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
    const members = id === "free" ? usersByPlan.free : paying[id];
    const cost30Usd = costByPlan[id] * scale;
    const costPerUserUsd = members > 0 ? cost30Usd / members : 0;
    const costPerUserEurCents = Math.round((costPerUserUsd / 10_000) * money.usdToEur);
    const listPrice = monthlyRevenue(plans[id], "month", money);
    const netPerUser = id === "free" ? 0 : members > 0 ? Math.round(netByPlan[id] / members) || listPrice.netCents : listPrice.netCents;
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
    const [totalUsers, signups, usage, subscriptions] = await Promise.all([
      repo.adminCountUsers(),
      repo.adminSignupsSince(since),
      repo.adminUsageSince(usageSince),
      repo.adminListSubscriptions(),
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
    const [sub, totals, devices, recent] = await Promise.all([
      repo.getSubscription(user.id),
      repo.usageTotals(user.id, now),
      repo.listDevices(user.id),
      repo.adminRecentUsage(user.id, 50),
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
    });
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
