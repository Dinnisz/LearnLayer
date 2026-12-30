import { canonicalEmail, mailboxKey } from "../email";
import type {
  ExplanationReport,
  Feedback,
  PromoCode,
  PromoPayment,
  PromoStats,
  WaitlistEntry,
  AdminAction,
  AdminBreakdownRow,
  ModelError,
  AdminUsageRow,
  AppCode,
  Consent,
  MemoryBlob,
  MemoryDeviceKey,
  PutBlobResult,
  QuotaLimits,
  UserExport,
  Device,
  EmailCode,
  Identity,
  IdentityProvider,
  OAuthState,
  Repo,
  Session,
  Subscription,
  UsageEntry,
  UsageTotals,
  User,
  WebSession,
} from "../types";

function monthStart(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1));
}

function dayStart(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
}

/** Monday 00:00 UTC of the week that contains `now`. */
function weekStart(now: Date): Date {
  const day = dayStart(now);
  const weekday = day.getUTCDay(); // 0 Sun .. 6 Sat
  const sinceMonday = (weekday + 6) % 7;
  return new Date(day.getTime() - sinceMonday * 24 * 60 * 60 * 1000);
}

function utcDay(at: Date): string {
  return at.toISOString().slice(0, 10);
}

function costCap(limit: number, continuation: boolean | undefined): number {
  return continuation ? Math.floor(limit * 1.1) : limit;
}

/** In-process store for tests and for `wrangler dev` before Neon exists. */
export class MemoryRepo implements Repo {
  users: User[] = [];
  codes: EmailCode[] = [];
  devices: Device[] = [];
  sessions: Session[] = [];
  subscriptions: Subscription[] = [];
  usage: UsageEntry[] = [];
  /** This month's spend of erased accounts, by mailbox hash (migration 0008). */
  deletedUsage: Array<{ mailboxHash: string; costUsdMicros: number; createdAt: Date }> = [];
  events = new Map<string, string>();
  identities: Identity[] = [];
  webSessions: WebSession[] = [];
  oauthStates = new Map<string, OAuthState>();
  appCodes: AppCode[] = [];
  authTokenUses = new Map<string, Date>();
  consents: Consent[] = [];
  memoryBlobs: MemoryBlob[] = [];
  memoryKeys: MemoryDeviceKey[] = [];
  processedEvents = new Set<string>();
  adminActions: AdminAction[] = [];
  quotaResets = new Map<string, Date>();
  modelErrors: ModelError[] = [];
  waitlist: WaitlistEntry[] = [];
  feedback: Feedback[] = [];
  reports: ExplanationReport[] = [];
  promoCodes: PromoCode[] = [];
  promoPayments: PromoPayment[] = [];
  promoSignups = new Map<string, number>();

  /** Usage before a reset no longer counts toward the caps. */
  private counts(row: UsageEntry): boolean {
    const reset = this.quotaResets.get(row.userId);
    return !reset || row.createdAt >= reset;
  }

  reset(): void {
    this.users = [];
    this.codes = [];
    this.devices = [];
    this.sessions = [];
    this.subscriptions = [];
    this.usage = [];
    this.deletedUsage = [];
    this.events.clear();
    this.identities = [];
    this.webSessions = [];
    this.oauthStates.clear();
    this.appCodes = [];
    this.authTokenUses.clear();
    this.consents = [];
    this.memoryBlobs = [];
    this.memoryKeys = [];
    this.processedEvents.clear();
    this.adminActions = [];
    this.quotaResets.clear();
    this.modelErrors = [];
    this.waitlist = [];
    this.feedback = [];
    this.reports = [];
    this.promoCodes = [];
    this.promoPayments = [];
    this.promoSignups.clear();
  }

  async findUserByEmail(email: string): Promise<User | null> {
    return this.users.find((user) => user.email === email) ?? null;
  }

  async findUserById(id: string): Promise<User | null> {
    return this.users.find((user) => user.id === id) ?? null;
  }

  async insertUser(user: User): Promise<void> {
    this.users.push(user);
  }

  async latestLiveCode(email: string, now: Date): Promise<EmailCode | null> {
    const rows = this.codes
      .filter((code) => code.email === email && code.consumedAt == null && code.expiresAt > now)
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
    return rows[0] ?? null;
  }

  async insertCode(code: EmailCode): Promise<void> {
    this.codes.push(code);
  }

  async consumeCode(id: string, at: Date): Promise<void> {
    const code = this.codes.find((row) => row.id === id);
    if (code) code.consumedAt = at;
  }

  async takeCodeAttempt(id: string, maxAttempts: number): Promise<boolean> {
    const code = this.codes.find((row) => row.id === id);
    if (!code || code.attempts >= maxAttempts) return false;
    code.attempts += 1;
    return true;
  }

  async consumeCodeOnce(id: string, at: Date): Promise<boolean> {
    const code = this.codes.find((row) => row.id === id);
    if (!code || code.consumedAt) return false;
    code.consumedAt = at;
    return true;
  }

  async insertDevice(device: Device): Promise<void> {
    this.devices.push(device);
  }

  async touchDevice(id: string, at: Date): Promise<void> {
    const device = this.devices.find((row) => row.id === id);
    if (device) device.lastSeenAt = at;
  }

  async insertSession(session: Session): Promise<void> {
    this.sessions.push(session);
  }

  async findSessionByHash(hash: string): Promise<Session | null> {
    return this.sessions.find((session) => session.refreshHash === hash) ?? null;
  }

  async revokeSession(id: string, at: Date): Promise<void> {
    const session = this.sessions.find((row) => row.id === id);
    if (session) session.revokedAt = at;
  }

  async revokeSessionOnce(id: string, at: Date): Promise<boolean> {
    const session = this.sessions.find((row) => row.id === id);
    if (!session || session.revokedAt) return false;
    session.revokedAt = at;
    return true;
  }

  async getSubscription(userId: string): Promise<Subscription | null> {
    return this.subscriptions.find((row) => row.userId === userId) ?? null;
  }

  async upsertSubscription(sub: Subscription): Promise<void> {
    const index = this.subscriptions.findIndex((row) => row.userId === sub.userId);
    if (index >= 0) this.subscriptions[index] = sub;
    else this.subscriptions.push(sub);
  }

  async findUserIdByPaddleCustomer(customerId: string): Promise<string | null> {
    return this.subscriptions.find((row) => row.paddleCustomerId === customerId)?.userId ?? null;
  }

  async usageTotals(userId: string, now: Date): Promise<UsageTotals> {
    const day = dayStart(now).getTime();
    const week = weekStart(now).getTime();
    const month = monthStart(now).getTime();
    let dailyRequests = 0;
    let monthlyRequests = 0;
    let dailyCostMicros = 0;
    let weeklyCostMicros = 0;
    let monthlyCostMicros = 0;
    for (const entry of this.usage) {
      if (entry.userId !== userId || !this.counts(entry)) continue;
      const stamp = entry.createdAt.getTime();
      if (stamp >= month) {
        monthlyRequests += 1;
        monthlyCostMicros += entry.costUsdMicros;
      }
      if (stamp >= week) weeklyCostMicros += entry.costUsdMicros;
      if (stamp >= day) {
        dailyRequests += 1;
        dailyCostMicros += entry.costUsdMicros;
      }
    }
    return { dailyRequests, monthlyRequests, dailyCostMicros, weeklyCostMicros, monthlyCostMicros };
  }

  async insertUsage(entry: UsageEntry): Promise<void> {
    this.usage.push(entry);
  }

  async updateUsage(id: string, fields: { promptTokens: number; completionTokens: number; costUsdMicros: number; cachedTokens?: number }): Promise<void> {
    const entry = this.usage.find((row) => row.id === id);
    if (entry) Object.assign(entry, fields);
  }

  async deleteUsage(id: string): Promise<void> {
    this.usage = this.usage.filter((row) => row.id !== id);
  }

  async hasPaddleEvent(eventId: string): Promise<boolean> {
    return this.events.has(eventId);
  }

  async recordPaddleEvent(eventId: string, type: string): Promise<boolean> {
    if (this.events.has(eventId)) return false;
    this.events.set(eventId, type);
    return true;
  }

  async findIdentity(provider: IdentityProvider, subject: string): Promise<Identity | null> {
    return this.identities.find((row) => row.provider === provider && row.subject === subject) ?? null;
  }

  async insertIdentity(identity: Identity): Promise<"inserted" | "exists"> {
    if (this.identities.some((row) => row.provider === identity.provider && row.subject === identity.subject)) return "exists";
    this.identities.push(identity);
    return "inserted";
  }

  async setDisplayNameIfEmpty(id: string, name: string): Promise<void> {
    const user = this.users.find((row) => row.id === id);
    if (user && !user.displayName) user.displayName = name;
  }

  async insertWebSession(session: WebSession): Promise<void> {
    this.webSessions.push(session);
  }

  async findWebSessionByHash(hash: string): Promise<WebSession | null> {
    return this.webSessions.find((row) => row.secretHash === hash) ?? null;
  }

  async revokeAllWebSessions(userId: string, at: Date): Promise<number> {
    let count = 0;
    for (const session of this.webSessions) {
      if (session.userId === userId && !session.revokedAt) {
        session.revokedAt = at;
        count += 1;
      }
    }
    return count;
  }

  async revokeWebSession(id: string, at: Date): Promise<void> {
    const session = this.webSessions.find((row) => row.id === id);
    if (session) session.revokedAt = at;
  }

  async insertOAuthState(state: OAuthState): Promise<void> {
    this.oauthStates.set(state.stateHash, state);
  }

  async consumeOAuthState(hash: string, now: Date): Promise<OAuthState | null> {
    const state = this.oauthStates.get(hash) ?? null;
    if (!state) return null;
    this.oauthStates.delete(hash);
    if (state.expiresAt <= now) return null;
    return state;
  }

  async insertAppCode(code: AppCode): Promise<void> {
    this.appCodes.push(code);
  }

  async takeAppCode(hash: string, now: Date): Promise<{ ok: true; code: AppCode } | { ok: false; error: "missing" | "replayed" | "expired" }> {
    const code = this.appCodes.find((row) => row.codeHash === hash);
    if (!code) return { ok: false, error: "missing" };
    if (code.consumedAt) return { ok: false, error: "replayed" };
    if (code.expiresAt <= now) return { ok: false, error: "expired" };
    code.consumedAt = now;
    return { ok: true, code };
  }

  async takeAuthToken(hash: string, expiresAt: Date, now: Date): Promise<"ok" | "replayed"> {
    for (const [key, exp] of this.authTokenUses) {
      if (exp <= now) this.authTokenUses.delete(key);
    }
    if (this.authTokenUses.has(hash)) return "replayed";
    this.authTokenUses.set(hash, expiresAt);
    return "ok";
  }

  async deleteAccount(userId: string): Promise<void> {
    const user = this.users.find((row) => row.id === userId);
    if (user) {
      // The month an erased account spent stays with its mailbox (ronda 2, M1), without the user.
      const now = new Date();
      const month = monthStart(now);
      const mailboxHash = await mailboxKey(user.email);
      this.deletedUsage = this.deletedUsage.filter((row) => row.createdAt >= month);
      for (const row of this.usage) {
        if (row.userId === userId && row.createdAt >= month && this.counts(row)) {
          this.deletedUsage.push({ mailboxHash, costUsdMicros: row.costUsdMicros, createdAt: row.createdAt });
        }
      }
    }
    this.users = this.users.filter((row) => row.id !== userId);
    this.devices = this.devices.filter((row) => row.userId !== userId);
    this.sessions = this.sessions.filter((row) => row.userId !== userId);
    this.subscriptions = this.subscriptions.filter((row) => row.userId !== userId);
    this.usage = this.usage.filter((row) => row.userId !== userId);
    this.identities = this.identities.filter((row) => row.userId !== userId);
    this.webSessions = this.webSessions.filter((row) => row.userId !== userId);
    this.appCodes = this.appCodes.filter((row) => row.userId !== userId);
    this.consents = this.consents.filter((row) => row.userId !== userId);
    this.memoryBlobs = this.memoryBlobs.filter((row) => row.userId !== userId);
    this.memoryKeys = this.memoryKeys.filter((row) => row.userId !== userId);
    this.quotaResets.delete(userId);
    this.modelErrors = this.modelErrors.filter((row) => row.userId !== userId);
    this.feedback = this.feedback.filter((row) => row.userId !== userId);
    this.reports = this.reports.filter((row) => row.userId !== userId);
    this.promoPayments = this.promoPayments.map((row) => (row.userId === userId ? { ...row, userId: null } : row));
    if (user) {
      this.codes = this.codes.filter((row) => row.email !== user.email);
      // The waitlist is keyed by address, not user, so it goes by address too (ronda 2, B12).
      this.waitlist = this.waitlist.filter((row) => row.email.toLowerCase() !== user.email.toLowerCase());
    }
  }

  async ping(): Promise<void> {}

  async adminCountUsers(): Promise<number> {
    return this.users.length;
  }

  async adminSignupsSince(since: Date): Promise<Array<{ day: string; count: number }>> {
    const counts = new Map<string, number>();
    for (const user of this.users) {
      if (user.createdAt < since) continue;
      const day = utcDay(user.createdAt);
      counts.set(day, (counts.get(day) ?? 0) + 1);
    }
    return [...counts].sort(([a], [b]) => a.localeCompare(b)).map(([day, count]) => ({ day, count }));
  }

  async adminUsageSince(since: Date): Promise<AdminUsageRow[]> {
    const rows = new Map<string, AdminUsageRow>();
    for (const entry of this.usage) {
      if (entry.createdAt < since) continue;
      const day = utcDay(entry.createdAt);
      const key = `${day}|${entry.userId}|${entry.kind}|${entry.model}`;
      const row = rows.get(key) ?? { day, userId: entry.userId, kind: entry.kind, model: entry.model, requests: 0, costUsdMicros: 0 };
      row.requests += 1;
      row.costUsdMicros += entry.costUsdMicros;
      rows.set(key, row);
    }
    return [...rows.values()];
  }

  async adminListSubscriptions(): Promise<Subscription[]> {
    return this.subscriptions.map((row) => ({ ...row }));
  }

  async adminSearchUsers(query: string, limit: number): Promise<User[]> {
    const needle = query.trim().toLowerCase();
    const matches = needle
      ? this.users.filter((row) => row.id === needle || row.email.toLowerCase().includes(needle))
      : [...this.users];
    return matches.sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime()).slice(0, limit);
  }

  async adminUsersByIds(ids: string[]): Promise<User[]> {
    const wanted = new Set(ids);
    return this.users.filter((row) => wanted.has(row.id));
  }

  async recordModelError(error: ModelError): Promise<void> {
    this.modelErrors.push(error);
  }

  async adminUsageBreakdown(since: Date): Promise<AdminBreakdownRow[]> {
    const rows = new Map<string, AdminBreakdownRow>();
    for (const entry of this.usage) {
      if (entry.createdAt < since) continue;
      const area = entry.area ?? null;
      const step = entry.step ?? null;
      const route = entry.route ?? null;
      const key = `${area}|${step}|${route}|${entry.kind}`;
      const row = rows.get(key) ?? { area, step, route, kind: entry.kind, requests: 0, costUsdMicros: 0, promptTokens: 0, cachedTokens: 0 };
      row.requests += 1;
      row.costUsdMicros += entry.costUsdMicros;
      row.promptTokens += entry.promptTokens;
      row.cachedTokens += entry.cachedTokens ?? 0;
      rows.set(key, row);
    }
    return [...rows.values()];
  }

  async adminErrorsSince(since: Date): Promise<Array<{ day: string; model: string; status: number; count: number }>> {
    const rows = new Map<string, { day: string; model: string; status: number; count: number }>();
    for (const error of this.modelErrors) {
      if (error.createdAt < since) continue;
      const day = utcDay(error.createdAt);
      const key = `${day}|${error.model}|${error.status}`;
      const row = rows.get(key) ?? { day, model: error.model, status: error.status, count: 0 };
      row.count += 1;
      rows.set(key, row);
    }
    return [...rows.values()];
  }

  async addToWaitlist(entry: WaitlistEntry): Promise<"added" | "exists"> {
    if (this.waitlist.some((row) => row.email === entry.email)) return "exists";
    this.waitlist.push(entry);
    return "added";
  }

  async insertFeedback(feedback: Feedback): Promise<void> {
    this.feedback.push(feedback);
  }

  async adminWaitlist(since: Date, limit: number) {
    const counts = new Map<string, number>();
    for (const row of this.waitlist) {
      if (row.createdAt < since) continue;
      const day = utcDay(row.createdAt);
      counts.set(day, (counts.get(day) ?? 0) + 1);
    }
    return {
      total: this.waitlist.length,
      byDay: [...counts].sort(([a], [b]) => a.localeCompare(b)).map(([day, count]) => ({ day, count })),
      latest: [...this.waitlist].sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime()).slice(0, limit),
    };
  }

  async adminListFeedback(limit: number) {
    return [...this.feedback]
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .slice(0, limit)
      .map((row) => ({ ...row, email: this.users.find((u) => u.id === row.userId)?.email ?? null }));
  }

  async insertReport(report: ExplanationReport): Promise<void> {
    this.reports.push({ ...report });
  }

  async adminListReports(resolved: boolean, limit: number) {
    return {
      open: this.reports.filter((row) => row.resolvedAt === null).length,
      reports: this.reports
        .filter((row) => (row.resolvedAt !== null) === resolved)
        .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
        .slice(0, limit)
        .map((row) => ({ ...row, email: this.users.find((u) => u.id === row.userId)?.email ?? null })),
    };
  }

  async adminResolveReport(id: string, at: Date | null): Promise<boolean> {
    const row = this.reports.find((report) => report.id === id);
    if (!row) return false;
    row.resolvedAt = at;
    return true;
  }

  async createPromoCode(code: PromoCode): Promise<"added" | "exists"> {
    if (this.promoCodes.some((row) => row.code === code.code)) return "exists";
    this.promoCodes.push({ ...code });
    return "added";
  }

  async findPromoCode(code: string): Promise<PromoCode | null> {
    const row = this.promoCodes.find((r) => r.code === code);
    return row ? { ...row } : null;
  }

  async findPromoCodeByDiscount(discountId: string): Promise<PromoCode | null> {
    const row = this.promoCodes.find((r) => r.paddleDiscountId === discountId);
    return row ? { ...row } : null;
  }

  async setPromoCodeActive(code: string, active: boolean): Promise<void> {
    const row = this.promoCodes.find((r) => r.code === code);
    if (row) row.active = active;
  }

  async recordPromoPayment(payment: PromoPayment): Promise<void> {
    if (this.promoPayments.some((row) => row.transactionId === payment.transactionId)) return;
    this.promoPayments.push(payment);
  }

  async countPromoSignup(code: string, _now: Date): Promise<void> {
    if (!this.promoCodes.some((row) => row.code === code && row.active)) return;
    this.promoSignups.set(code, (this.promoSignups.get(code) ?? 0) + 1);
  }

  async adminPromoStats(): Promise<PromoStats[]> {
    return [...this.promoCodes]
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .map((code) => {
        const payments = this.promoPayments.filter((p) => p.code === code.code);
        const revenue = new Map<string, number>();
        for (const p of payments) revenue.set(p.currency, (revenue.get(p.currency) ?? 0) + p.totalCents);
        return {
          ...code,
          signups: this.promoSignups.get(code.code) ?? 0,
          customers: new Set(payments.map((p) => p.userId ?? `gone:${p.transactionId}`)).size,
          payments: payments.length,
          revenue: [...revenue].sort(([a], [b]) => a.localeCompare(b)).map(([currency, cents]) => ({ currency, cents })),
        };
      });
  }

  async adminCostSince(since: Date): Promise<number> {
    return this.usage.filter((row) => row.createdAt >= since).reduce((sum, row) => sum + row.costUsdMicros, 0);
  }

  async adminRecordAction(action: AdminAction): Promise<void> {
    this.adminActions.push(action);
  }

  async adminListActions(targetUserId: string | null, limit: number): Promise<AdminAction[]> {
    return this.adminActions
      .filter((row) => targetUserId == null || row.targetUserId === targetUserId)
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .slice(0, limit);
  }

  async setQuotaReset(userId: string, at: Date): Promise<void> {
    this.quotaResets.set(userId, at);
  }

  async adminRecentUsage(userId: string, limit: number): Promise<UsageEntry[]> {
    return this.usage
      .filter((row) => row.userId === userId)
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .slice(0, limit);
  }

  async listDevices(userId: string) {
    return this.devices.filter((row) => row.userId === userId).map((row) => ({ ...row, revokedAt: row.revokedAt ?? null }));
  }

  async revokeDevice(userId: string, deviceId: string, at: Date): Promise<boolean> {
    const device = this.devices.find((row) => row.id === deviceId && row.userId === userId);
    if (!device) return false;
    device.revokedAt ??= at;
    for (const session of this.sessions) if (session.deviceId === deviceId && !session.revokedAt) session.revokedAt = at;
    return true;
  }

  async isDeviceActive(deviceId: string): Promise<boolean> {
    const device = this.devices.find((row) => row.id === deviceId);
    return !!device && !device.revokedAt;
  }

  // Single-threaded: the check and the insert cannot interleave with another request.
  async reserveUsage(entry: UsageEntry, limits: QuotaLimits, now: Date): Promise<string | null> {
    const owners = new Set([entry.userId]);
    if (limits.perMailbox) {
      const me = this.users.find((row) => row.id === entry.userId);
      if (me) {
        const key = canonicalEmail(me.email);
        for (const user of this.users) if (canonicalEmail(user.email) === key) owners.add(user.id);
      }
    }
    let dailyRequests = 0;
    let dailyCost = 0, weeklyCost = 0, monthlyCost = 0;
    const day = dayStart(now).getTime();
    const week = weekStart(now).getTime();
    const month = monthStart(now).getTime();
    const rows: Array<{ costUsdMicros: number; createdAt: Date }> = this.usage.filter((row) => owners.has(row.userId) && this.counts(row));
    if (limits.perMailbox) {
      const me = this.users.find((row) => row.id === entry.userId);
      const mailboxHash = me ? await mailboxKey(me.email) : null;
      for (const row of this.deletedUsage) if (row.mailboxHash === mailboxHash) rows.push(row);
    }
    for (const row of rows) {
      const stamp = row.createdAt.getTime();
      if (stamp >= month) monthlyCost += row.costUsdMicros;
      if (stamp >= week) weeklyCost += row.costUsdMicros;
      if (stamp >= day) {
        dailyRequests += 1;
        dailyCost += row.costUsdMicros;
      }
    }
    const next = entry.costUsdMicros;
    if (dailyCost + next > costCap(limits.dailyCostMicros, limits.continuation)) return "quota_daily";
    if (limits.weeklyCostMicros != null && weeklyCost + next > costCap(limits.weeklyCostMicros, limits.continuation)) {
      return "quota_weekly";
    }
    if (monthlyCost + next > costCap(limits.monthlyCostMicros, limits.continuation)) return "quota_monthly";
    if (dailyRequests >= limits.dailyRequestBackstop) return "quota_daily";
    this.usage.push(entry);
    return null;
  }

  async claimPaddleEvent(eventId: string, type: string, _at?: Date): Promise<boolean> {
    if (this.events.has(eventId)) return false;
    this.events.set(eventId, type);
    return true;
  }

  async finishPaddleEvent(eventId: string, _at?: Date): Promise<void> {
    this.processedEvents.add(eventId);
  }

  async releasePaddleEvent(eventId: string): Promise<void> {
    if (!this.processedEvents.has(eventId)) this.events.delete(eventId);
  }

  async recordConsent(consent: Consent): Promise<void> {
    const exists = this.consents.some((row) => row.userId === consent.userId && row.document === consent.document && row.version === consent.version);
    if (!exists) this.consents.push(consent);
  }

  async listConsents(userId: string): Promise<Consent[]> {
    return this.consents.filter((row) => row.userId === userId);
  }

  async putMemoryBlob(blob: MemoryBlob, expectedVersion: number): Promise<PutBlobResult> {
    const index = this.memoryBlobs.findIndex((row) => row.userId === blob.userId && row.blobId === blob.blobId);
    const current = index >= 0 ? this.memoryBlobs[index].version : 0;
    if (current !== expectedVersion) return { ok: false, currentVersion: current };
    const next = { ...blob, version: current + 1 };
    if (index >= 0) this.memoryBlobs[index] = next;
    else this.memoryBlobs.push(next);
    return { ok: true, version: next.version };
  }

  async listMemoryBlobs(userId: string, since: Date | null): Promise<MemoryBlob[]> {
    return this.memoryBlobs.filter((row) => row.userId === userId && (!since || row.updatedAt > since));
  }

  async putDeviceKey(key: MemoryDeviceKey): Promise<void> {
    const index = this.memoryKeys.findIndex((row) => row.deviceId === key.deviceId && row.keyVersion === key.keyVersion);
    if (index >= 0) this.memoryKeys[index] = key;
    else this.memoryKeys.push(key);
  }

  async listDeviceKeys(userId: string): Promise<MemoryDeviceKey[]> {
    return this.memoryKeys.filter((row) => row.userId === userId);
  }

  async exportUser(userId: string): Promise<UserExport | null> {
    const user = this.users.find((row) => row.id === userId);
    if (!user) return null;
    return {
      user,
      identities: this.identities.filter((row) => row.userId === userId).map(({ userId: _u, ...rest }) => rest),
      devices: await this.listDevices(userId),
      sessions: this.sessions.filter((row) => row.userId === userId).map((row) => ({ id: row.id, deviceId: row.deviceId, createdAt: row.createdAt, expiresAt: row.expiresAt, revokedAt: row.revokedAt })),
      webSessions: this.webSessions.filter((row) => row.userId === userId).map((row) => ({ id: row.id, createdAt: row.createdAt, expiresAt: row.expiresAt, revokedAt: row.revokedAt })),
      subscription: (await this.getSubscription(userId)) ?? null,
      usage: this.usage.filter((row) => row.userId === userId),
      consents: await this.listConsents(userId),
      memoryBlobs: await this.listMemoryBlobs(userId, null),
      memoryDeviceKeys: await this.listDeviceKeys(userId),
      feedback: this.feedback
        .filter((row) => row.userId === userId)
        .map(({ userId: _u, ...rest }) => rest),
      reports: this.reports.filter((row) => row.userId === userId).map(({ userId: _u, ...rest }) => rest),
      waitlist: this.waitlist
        .filter((row) => row.email.toLowerCase() === user.email.toLowerCase())
        .map(({ id: _id, ...rest }) => rest),
    };
  }
}

let memory: MemoryRepo | undefined;

export function sharedMemory(): MemoryRepo {
  memory ??= new MemoryRepo();
  return memory;
}
