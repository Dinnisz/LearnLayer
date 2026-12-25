// Port of LearnLayer/Settings/PlanSettingsTab.swift @ ref 2026-11-04

import { useEffect } from "react";
import { monthlyAllowance, PlanDefaults } from "@core/account/accountModel";
import { credits, nearestWindow, type UsageWindow } from "@core/ai/backendClient";
import { resetClock } from "@core/ai/modelClient";
import { useAccount } from "../../../account/accountStore";
import {
  SettingsButton,
  SettingsGroup,
  SettingsPage,
  SettingsProgressBar,
  SettingsSurface,
} from "../../../components/settings/SettingsKit";
import { useLanguage, useT } from "../../../i18n";
import { SignInRow } from "./AccountPane";

/** The plan the server enforces. Upgrade opens the website checkout, which asks you to sign in there. */
export function PlanPane() {
  const t = useT();
  const language = useLanguage();
  const { state, model } = useAccount();

  useEffect(() => {
    void model?.refresh();
  }, [model]);

  const offer = (...ids: string[]) => state.plans.find((plan) => ids.includes(plan.id));
  const free = offer("free");
  const plus = offer("plus", "paid");
  const pro = offer("pro");
  // "free", "plus" or "pro". An older server's "paid" is Plus.
  const planID = state.snapshot?.plan.id ?? "free";
  const currentID = planID === "paid" ? "plus" : planID;

  // A Plus given by us has no subscription to change, so the site has nothing to offer there.
  const canMoveToPro = currentID === "plus" && state.snapshot?.plan.status !== "comped";

  const price = (cents: number) =>
    new Intl.NumberFormat(language, { style: "currency", currency: plus?.currency ?? "EUR" }).format(cents / 100);
  const perk = (count: number) => t("%lld credits a month.", count);

  const usage = state.snapshot?.usage;
  // The server's own limit (`monthlyAllowance`); the plan's offer only when it sends none.
  const monthlyCredits = monthlyAllowance(usage, state.plans, planID);
  // A bar for the day and one for the week: the week is a fixed quarter of the month (unused credits are not carried
  // over) and the day a share of the week, so the student sees both caps and when each comes back.
  const day = windowCredits(usage?.daily);
  const week = windowCredits(usage?.weekly);
  const clock = (at: Date) => resetClock(at, language);
  // An older server without credit windows: one line for the month, as before.
  const nearest = usage ? nearestWindow(usage) : null;
  const used = nearest ? credits(nearest.used) : credits(usage?.monthlyCostUsdMicros ?? 0);
  const allowance = nearest ? credits(nearest.limit) : monthlyCredits;
  const resetsAt = nearest?.resetsAt ?? usage?.resetsMonthlyAt;
  const monthUsed = usage?.monthly ? credits(usage.monthly.usedUsdMicros) : credits(usage?.monthlyCostUsdMicros ?? 0);

  return (
    <SettingsPage title={t("Plan & usage")} subtitle={t("Your plan, what you’ve used and what’s next.")}>
      {/* A spent day or week has its own line with the time it comes back, below its bar. */}
      {state.banner && !day?.spent && !week?.spent ? <p className="plan-banner">{t(state.banner)}</p> : null}

      <SettingsGroup header={t("Your plan")}>
        <div className="plan-current">
          <div className="plan-current-head">
            <div className="settings-row-text">
              <strong className="plan-current-name">
                {currentID === "pro" ? t("Pro") : currentID === "plus" ? t("Plus") : t("Free")}
              </strong>
              <span className="settings-row-detail">{perk(monthlyCredits)}</span>
            </div>
            {currentID === "free" ? (
              <SettingsButton onClick={() => model?.upgradeMonthly()}>{t("Upgrade")}</SettingsButton>
            ) : canMoveToPro ? (
              <SettingsButton onClick={() => model?.openProUpgrade()}>{t("Upgrade to Pro")}</SettingsButton>
            ) : null}
          </div>
          {state.isSignedIn && (day || week) ? (
            <div className="plan-usage">
              {day ? (
                <UsageBar
                  title={t("Today")}
                  count={t("%lld of %lld credits", day.used, day.limit)}
                  resets={t("Resets at %@", clock(day.resetsAt).time)}
                  fraction={day.fraction}
                />
              ) : null}
              {week ? (
                <UsageBar
                  title={t("This week")}
                  count={t("%lld of %lld credits", week.used, week.limit)}
                  resets={t("Resets %1$@ at %2$@", clock(week.resetsAt).weekday, clock(week.resetsAt).time)}
                  fraction={week.fraction}
                />
              ) : null}
              <p className="settings-row-detail">
                {t("%lld of %lld credits used this month.", monthUsed, monthlyCredits)}{" "}
                {day && week
                  ? t(
                      "Each week has a quarter of your monthly credits. What you don’t use is not carried over. One day can use up to %lld of them.",
                      day.limit,
                    )
                  : null}
              </p>
              {/* The week first: when it is spent, the day's room does not help. What the server does past a cap
                  (`quotaCode`): a new answer that would cost more is refused until it resets; one already saved opens
                  at no cost. */}
              {week?.spent ? (
                <p className="settings-row-detail plan-usage-over" role="status">
                  {t(
                    "You’ve used this week’s credits. New answers wait until %1$@ at %2$@; saved ones still open.",
                    clock(week.resetsAt).weekday,
                    clock(week.resetsAt).time,
                  )}
                </p>
              ) : day?.spent ? (
                <p className="settings-row-detail plan-usage-over" role="status">
                  {t(
                    "You’ve reached today’s limit. More credits at %@; the rest of your week is still there.",
                    clock(day.resetsAt).time,
                  )}
                </p>
              ) : null}
            </div>
          ) : state.isSignedIn ? (
            <div className="plan-usage">
              <div className="plan-usage-line">
                <span className="plan-usage-count">{t("%lld of %lld credits used this month", used, allowance)}</span>
                {resetsAt ? (
                  <span className="settings-row-detail">
                    {t(
                      "Resets %@",
                      new Intl.DateTimeFormat(language, {
                        month: "long",
                        day: "numeric",
                        hour: "2-digit",
                        minute: "2-digit",
                      }).format(resetsAt),
                    )}
                  </span>
                ) : null}
              </div>
              <SettingsProgressBar fraction={allowance === 0 ? 0 : used / allowance} />
              {allowance > 0 && used >= allowance ? (
                <p className="settings-row-detail plan-usage-over" role="status">
                  {t(
                    "You’ve reached this plan’s credits for now. New answers wait until they reset; saved ones still open.",
                  )}
                </p>
              ) : null}
            </div>
          ) : null}
        </div>
      </SettingsGroup>

      <section className="settings-group">
        <h2>{t("Plans")}</h2>
        <div className="plan-cards">
          <PlanCard
            name={t("Free")}
            price={price(free?.monthlyPriceCents ?? 0)}
            perk={perk(free?.monthlyCreditLimit ?? PlanDefaults.freeMonthlyCredits)}
            isCurrent={currentID === "free"}
          />
          <PlanCard
            name={t("Plus")}
            price={price(plus?.monthlyPriceCents ?? PlanDefaults.paidMonthlyCents)}
            period={t("/ month")}
            perk={perk(plus?.monthlyCreditLimit ?? PlanDefaults.paidMonthlyCredits)}
            isCurrent={currentID === "plus"}
            isProminent={currentID === "free"}
            onUpgrade={() => model?.upgrade("plus")}
          />
          <PlanCard
            name={t("Pro")}
            price={price(pro?.monthlyPriceCents ?? PlanDefaults.proMonthlyCents)}
            period={t("/ month")}
            perk={perk(pro?.monthlyCreditLimit ?? PlanDefaults.proMonthlyCredits)}
            isCurrent={currentID === "pro"}
            isProminent={currentID === "free" || canMoveToPro}
            // Plus to Pro changes the existing subscription, on the site's account page.
            onUpgrade={() => (currentID === "plus" ? model?.openProUpgrade() : model?.upgrade("pro"))}
          />
        </div>
      </section>

      <SettingsGroup header={t("Account")} footer={t("Billed by Paddle. Tax is included.")}>
        <SignInRow />
      </SettingsGroup>
    </SettingsPage>
  );
}

/** One credit window in whole credits, or null when the plan has no such window. */
function windowCredits(window: UsageWindow | undefined) {
  if (!window || window.limitUsdMicros == null || window.limitUsdMicros <= 0) return null;
  const used = credits(window.usedUsdMicros);
  const limit = credits(window.limitUsdMicros);
  return {
    used,
    limit,
    resetsAt: window.resetsAt,
    fraction: Math.min(1, window.usedUsdMicros / window.limitUsdMicros),
    spent: window.usedUsdMicros >= window.limitUsdMicros,
  };
}

function UsageBar({
  title,
  count,
  resets,
  fraction,
}: {
  title: string;
  count: string;
  resets: string;
  fraction: number;
}) {
  return (
    <div className="plan-usage-window">
      <div className="plan-usage-line">
        <span className="plan-usage-count">
          <strong>{title}</strong> · {count}
        </span>
        <span className="settings-row-detail">{resets}</span>
      </div>
      <SettingsProgressBar fraction={fraction} />
    </div>
  );
}

function PlanCard({
  name,
  price,
  period,
  perk,
  isCurrent = false,
  isProminent = false,
  onUpgrade,
}: {
  name: string;
  price: string;
  period?: string;
  perk: string;
  isCurrent?: boolean;
  isProminent?: boolean;
  onUpgrade?: () => void;
}) {
  const t = useT();
  return (
    <SettingsSurface highlighted={isCurrent}>
      <div className="plan-card">
        <strong className="plan-card-name">{name}</strong>
        <div className="plan-card-price">
          <span className={price.length > 8 ? "small" : undefined}>{price}</span>
          {period ? <span className="settings-row-detail">{period}</span> : null}
        </div>
        <p className="plan-card-perk">{perk}</p>
        {isCurrent ? (
          <SettingsButton fillsWidth disabled>
            {t("Current plan")}
          </SettingsButton>
        ) : isProminent ? (
          <SettingsButton kind="prominent" fillsWidth onClick={onUpgrade}>
            {t("Upgrade")}
          </SettingsButton>
        ) : (
          <div className="plan-card-spacer" />
        )}
      </div>
    </SettingsSurface>
  );
}
