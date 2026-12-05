import { adminEmails } from "./admin";
import { loadConfig } from "./config";
import { claimOnce, postGate } from "./gate";
import { alert, log } from "./log";
import { spendGateName } from "./proxy";
import { repoFor } from "./db/repo";
import type { Env } from "./types";

/** Emails "sent" while ENVIRONMENT=test, so tests can read them. */
export const testOutbox: Array<{ to: string[]; subject: string; text: string }> = [];

function num(value: string | undefined, fallback: number): number {
  if (value == null || value.trim() === "") return fallback;
  const parsed = Number(value);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

const usd = (micros: number) => `$${(micros / 1_000_000).toFixed(2)}`;

/** Emails everyone in ADMIN_EMAILS through Resend. Never throws: an alert must not break a request. */
export async function notifyAdmins(env: Env, subject: string, text: string): Promise<boolean> {
  const to = [...adminEmails(env)];
  if (to.length === 0) return false;
  if (env.ENVIRONMENT === "test") {
    testOutbox.push({ to, subject, text });
    return true;
  }
  if (!env.RESEND_API_KEY) return false;
  try {
    const response = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: `Bearer ${env.RESEND_API_KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({ from: env.RESEND_FROM ?? "LearnLayer <hello@example.com>", to, subject: `[LearnLayer] ${subject}`, text }),
    });
    if (!response.ok) log("alerts.email_failed", { status: response.status }, "warn");
    return response.ok;
  } catch {
    log("alerts.email_failed", { status: 0 }, "warn");
    return false;
  }
}

export interface FiredAlert {
  kind: "daily" | "hourly" | "guard80";
  totalMicros: number;
  thresholdMicros: number;
}

/**
 * Runs every hour (Cron Trigger). Each alert goes out once per period: once a day for the
 * daily total, once an hour for a spike, once a month for the spend guard passing 80%.
 */
export async function checkCostAlerts(env: Env, now: Date): Promise<FiredAlert[]> {
  const repo = repoFor(env);
  const config = loadConfig(env);
  const dayStart = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  const day = dayStart.toISOString().slice(0, 10);
  const hour = now.toISOString().slice(0, 13);
  const month = day.slice(0, 7);
  const dailyLimit = num(env.ALERT_DAILY_COST_MICROS, 20_000_000);
  const hourlyLimit = num(env.ALERT_HOURLY_COST_MICROS, 5_000_000);
  const [today, lastHour, guard] = await Promise.all([
    repo.adminCostSince(dayStart),
    repo.adminCostSince(new Date(now.getTime() - 60 * 60 * 1000)),
    postGate(env, spendGateName(now), "/spend", { deltaMicros: 0, capMicros: config.spendKillMicros }),
  ]);
  const guardTotal = guard.totalMicros ?? 0;
  const candidates: Array<FiredAlert & { key: string; subject: string; text: string }> = [];
  if (today > dailyLimit) {
    candidates.push({
      kind: "daily", totalMicros: today, thresholdMicros: dailyLimit, key: `daily:${day}`,
      subject: `Gasto de hoje passou ${usd(dailyLimit)}`,
      text: `O gasto em modelos hoje (${day}, UTC) já vai em ${usd(today)}, acima do alerta de ${usd(dailyLimit)}.`,
    });
  }
  if (lastHour > hourlyLimit) {
    candidates.push({
      kind: "hourly", totalMicros: lastHour, thresholdMicros: hourlyLimit, key: `hourly:${hour}`,
      subject: `Pico de gasto: ${usd(lastHour)} na última hora`,
      text: `Na última hora gastaram-se ${usd(lastHour)} em modelos, acima do alerta de ${usd(hourlyLimit)}. Vê quem está a gastar em Custos e margem.`,
    });
  }
  if (config.spendKillMicros > 0 && guardTotal >= config.spendKillMicros * 0.8) {
    candidates.push({
      kind: "guard80", totalMicros: guardTotal, thresholdMicros: config.spendKillMicros, key: `guard80:${month}`,
      subject: `Guarda de gasto a ${Math.round((guardTotal / config.spendKillMicros) * 100)}%`,
      text: `Este mês já se gastaram ${usd(guardTotal)} de ${usd(config.spendKillMicros)}. Ao chegar ao teto, todos os pedidos param até ao próximo mês ou até subires SPEND_KILL_MICROS.`,
    });
  }
  const fired: FiredAlert[] = [];
  for (const candidate of candidates) {
    if (!(await claimOnce(env, candidate.key))) continue;
    const { key: _key, subject, text, ...rest } = candidate;
    alert(env, `cost.${candidate.kind}`, { totalMicros: rest.totalMicros, thresholdMicros: rest.thresholdMicros });
    await notifyAdmins(env, subject, `${text}\n\nPainel: ${(env.SITE_ORIGIN || "").replace(/\/$/, "")}/admin#costs`);
    fired.push(rest);
  }
  return fired;
}

/** The spend guard just stopped a request: tell the admins once this month. */
export async function notifySpendKill(env: Env, now: Date, totalMicros: number): Promise<void> {
  const month = now.toISOString().slice(0, 7);
  if (!(await claimOnce(env, `kill:${month}`))) return;
  await notifyAdmins(
    env,
    "Pedidos parados: chegou-se ao teto de gasto",
    `A guarda de gasto parou os pedidos aos modelos: ${usd(totalMicros)} gastos este mês. Para retomar, sobe SPEND_KILL_MICROS no Worker.`,
  );
}
