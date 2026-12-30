import { and, desc, eq, gt, gte, ilike, inArray, isNull, lt, or, sql } from "drizzle-orm";
import { drizzle } from "drizzle-orm/postgres-js";
import postgres from "postgres";
import { canonicalEmail, mailboxKey } from "../email";
import {
  appCodes,
  authTokenUses,
  devices,
  emailCodes,
  identities,
  oauthStates,
  paddleEvents,
  sessions,
  subscriptions,
  usageLedger,
  users,
  webSessions,
} from "./schema";
import type {
  ExplanationReport,
  PromoCode,
  AdminAction,
  AdminBreakdownRow,
  AdminUsageRow,
  AppCode,
  Consent,
  ConsentDocument,
  MemoryBlob,
  MemoryDeviceKey,
  UserExport,
  BillingInterval,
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

type Database = ReturnType<typeof drizzle>;

// Workers can't reuse a socket opened by another request, so each request
// gets its own client. Hyperdrive pools the real connections to Neon.
function db(connectionString: string): Database {
  const client = postgres(connectionString, { max: 5, prepare: false, fetch_types: false });
  return drizzle(client);
}

function monthStart(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1));
}

function dayStart(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
}

/** Monday 00:00 UTC of the week that contains `now`. */
function weekStart(now: Date): Date {
  const day = dayStart(now);
  const weekday = day.getUTCDay();
  const sinceMonday = (weekday + 6) % 7;
  return new Date(day.getTime() - sinceMonday * 24 * 60 * 60 * 1000);
}

function costCap(limit: number, continuation: boolean | undefined): number {
  return continuation ? Math.floor(limit * 1.1) : limit;
}

/** Usage before a user's quota reset (admin "repor quotas") no longer counts toward the caps. */
const afterReset = sql`${usageLedger.createdAt} >= coalesce((select qr.reset_at from quota_resets qr where qr.user_id = ${usageLedger.userId}), '-infinity'::timestamptz)`;

/** postgres-js can't bind a Date inside a raw `sql` template; bind the ISO string. */
const ts = (d: Date): string => d.toISOString();

export function createPostgresRepo(connectionString: string): Repo {
  const orm = db(connectionString);
  return {
    async findUserByEmail(email) {
      const rows = await orm.select().from(users).where(eq(users.email, email)).limit(1);
      return rows[0] ? mapUser(rows[0]) : null;
    },
    async findUserById(id) {
      const rows = await orm.select().from(users).where(eq(users.id, id)).limit(1);
      return rows[0] ? mapUser(rows[0]) : null;
    },
    async insertUser(user: User) {
      await orm.insert(users).values({ ...user, emailCanonical: canonicalEmail(user.email) });
    },
    async latestLiveCode(email, now) {
      const rows = await orm
        .select()
        .from(emailCodes)
        .where(and(eq(emailCodes.email, email), isNull(emailCodes.consumedAt), gte(emailCodes.expiresAt, now)))
        .orderBy(desc(emailCodes.createdAt))
        .limit(1);
      const row = rows[0];
      if (!row) return null;
      return {
        id: row.id,
        email: row.email,
        codeHash: row.codeHash,
        expiresAt: row.expiresAt,
        attempts: row.attempts,
        consumedAt: row.consumedAt,
        createdAt: row.createdAt,
      } satisfies EmailCode;
    },
    async insertCode(code: EmailCode) {
      await orm.insert(emailCodes).values(code);
    },
    async consumeCode(id, at) {
      await orm.update(emailCodes).set({ consumedAt: at }).where(eq(emailCodes.id, id));
    },
    async takeCodeAttempt(id, maxAttempts) {
      // One statement: the check and the increment can't be split by a parallel guess.
      const rows = await orm
        .update(emailCodes)
        .set({ attempts: sql`${emailCodes.attempts} + 1` })
        .where(and(eq(emailCodes.id, id), lt(emailCodes.attempts, maxAttempts), isNull(emailCodes.consumedAt)))
        .returning({ id: emailCodes.id });
      return rows.length > 0;
    },
    async consumeCodeOnce(id, at) {
      const rows = await orm
        .update(emailCodes)
        .set({ consumedAt: at })
        .where(and(eq(emailCodes.id, id), isNull(emailCodes.consumedAt)))
        .returning({ id: emailCodes.id });
      return rows.length > 0;
    },
    async insertDevice(device: Device) {
      await orm.insert(devices).values(device);
    },
    async touchDevice(id, at) {
      await orm.update(devices).set({ lastSeenAt: at }).where(eq(devices.id, id));
    },
    async insertSession(session: Session) {
      await orm.insert(sessions).values(session);
    },
    async findSessionByHash(hash) {
      const rows = await orm.select().from(sessions).where(eq(sessions.refreshHash, hash)).limit(1);
      const row = rows[0];
      if (!row) return null;
      return {
        id: row.id,
        userId: row.userId,
        deviceId: row.deviceId,
        refreshHash: row.refreshHash,
        expiresAt: row.expiresAt,
        revokedAt: row.revokedAt,
        createdAt: row.createdAt,
      } satisfies Session;
    },
    async revokeSession(id, at) {
      await orm.update(sessions).set({ revokedAt: at }).where(eq(sessions.id, id));
    },
    async revokeSessionOnce(id, at) {
      const rows = await orm
        .update(sessions)
        .set({ revokedAt: at })
        .where(and(eq(sessions.id, id), isNull(sessions.revokedAt)))
        .returning({ id: sessions.id });
      return rows.length > 0;
    },
    async getSubscription(userId) {
      const rows = await orm.select().from(subscriptions).where(eq(subscriptions.userId, userId)).limit(1);
      return rows[0] ? mapSubscription(rows[0]) : null;
    },
    async upsertSubscription(sub: Subscription) {
      await orm
        .insert(subscriptions)
        .values(sub)
        .onConflictDoUpdate({
          target: subscriptions.userId,
          set: {
            plan: sub.plan,
            status: sub.status,
            interval: sub.interval,
            paddleCustomerId: sub.paddleCustomerId,
            paddleSubscriptionId: sub.paddleSubscriptionId,
            currentPeriodEnd: sub.currentPeriodEnd,
            updatedAt: sub.updatedAt,
          },
        });
    },
    async findUserIdByPaddleCustomer(customerId) {
      const rows = await orm
        .select({ userId: subscriptions.userId })
        .from(subscriptions)
        .where(eq(subscriptions.paddleCustomerId, customerId))
        .limit(1);
      return rows[0]?.userId ?? null;
    },
    async usageTotals(userId, now): Promise<UsageTotals> {
      const rows = await orm
        .select({
          dailyRequests: sql<number>`count(*) filter (where ${usageLedger.createdAt} >= ${ts(dayStart(now))})`.mapWith(Number),
          monthlyRequests: sql<number>`count(*)`.mapWith(Number),
          dailyCost: sql<number>`coalesce(sum(${usageLedger.costUsdMicros}) filter (where ${usageLedger.createdAt} >= ${ts(dayStart(now))}), 0)`.mapWith(Number),
          weeklyCost: sql<number>`coalesce(sum(${usageLedger.costUsdMicros}) filter (where ${usageLedger.createdAt} >= ${ts(weekStart(now))}), 0)`.mapWith(Number),
          monthlyCost: sql<number>`coalesce(sum(${usageLedger.costUsdMicros}), 0)`.mapWith(Number),
        })
        .from(usageLedger)
        .where(and(eq(usageLedger.userId, userId), gte(usageLedger.createdAt, monthStart(now)), afterReset));
      const row = rows[0];
      return {
        dailyRequests: row?.dailyRequests ?? 0,
        monthlyRequests: row?.monthlyRequests ?? 0,
        dailyCostMicros: row?.dailyCost ?? 0,
        weeklyCostMicros: row?.weeklyCost ?? 0,
        monthlyCostMicros: row?.monthlyCost ?? 0,
      };
    },
    async insertUsage(entry: UsageEntry) {
      await orm.insert(usageLedger).values(entry);
    },
    async updateUsage(id, fields) {
      await orm.update(usageLedger).set(fields).where(eq(usageLedger.id, id));
    },
    async deleteUsage(id) {
      await orm.delete(usageLedger).where(eq(usageLedger.id, id));
    },
    async hasPaddleEvent(eventId) {
      const rows = await orm.select({ eventId: paddleEvents.eventId }).from(paddleEvents).where(eq(paddleEvents.eventId, eventId)).limit(1);
      return rows.length > 0;
    },
    async recordPaddleEvent(eventId, type, at) {
      const inserted = await orm
        .insert(paddleEvents)
        .values({ eventId, type, receivedAt: at })
        .onConflictDoNothing()
        .returning({ eventId: paddleEvents.eventId });
      return inserted.length > 0;
    },
    async findIdentity(provider, subject) {
      const rows = await orm
        .select()
        .from(identities)
        .where(and(eq(identities.provider, provider), eq(identities.subject, subject)))
        .limit(1);
      return rows[0] ? mapIdentity(rows[0]) : null;
    },
    async insertIdentity(identity: Identity) {
      const inserted = await orm
        .insert(identities)
        .values(identity)
        .onConflictDoNothing({ target: [identities.provider, identities.subject] })
        .returning({ id: identities.id });
      return inserted.length > 0 ? "inserted" : "exists";
    },
    async setDisplayNameIfEmpty(id, name) {
      await orm
        .update(users)
        .set({ displayName: name })
        .where(and(eq(users.id, id), or(isNull(users.displayName), eq(users.displayName, ""))));
    },
    async insertWebSession(session: WebSession) {
      await orm.insert(webSessions).values(session);
    },
    async findWebSessionByHash(hash) {
      const rows = await orm.select().from(webSessions).where(eq(webSessions.secretHash, hash)).limit(1);
      const row = rows[0];
      if (!row) return null;
      return {
        id: row.id,
        userId: row.userId,
        secretHash: row.secretHash,
        csrfToken: row.csrfToken,
        expiresAt: row.expiresAt,
        revokedAt: row.revokedAt,
        createdAt: row.createdAt,
      } satisfies WebSession;
    },
    async revokeAllWebSessions(userId, at) {
      const rows = await orm
        .update(webSessions)
        .set({ revokedAt: at })
        .where(and(eq(webSessions.userId, userId), isNull(webSessions.revokedAt)))
        .returning({ id: webSessions.id });
      return rows.length;
    },
    async revokeWebSession(id, at) {
      await orm.update(webSessions).set({ revokedAt: at }).where(eq(webSessions.id, id));
    },
    async insertOAuthState(state: OAuthState) {
      await orm.insert(oauthStates).values(state);
    },
    async consumeOAuthState(hash, now) {
      const removed = await orm.delete(oauthStates).where(eq(oauthStates.stateHash, hash)).returning();
      const row = removed[0];
      if (!row || row.expiresAt <= now) return null;
      return {
        stateHash: row.stateHash,
        provider: row.provider === "google" ? "google" : "apple",
        nonce: row.nonce,
        codeVerifier: row.codeVerifier,
        codeChallenge: row.codeChallenge,
        appRedirect: row.appRedirect,
        appState: row.appState,
        nextPath: row.nextPath,
        lang: row.lang,
        expiresAt: row.expiresAt,
      } satisfies OAuthState;
    },
    async insertAppCode(code: AppCode) {
      await orm.insert(appCodes).values(code);
    },
    async takeAppCode(hash, now) {
      const taken = await orm
        .update(appCodes)
        .set({ consumedAt: now })
        .where(and(eq(appCodes.codeHash, hash), isNull(appCodes.consumedAt), gt(appCodes.expiresAt, now)))
        .returning();
      const row = taken[0];
      if (row) return { ok: true as const, code: mapAppCode(row) };
      const existing = await orm.select().from(appCodes).where(eq(appCodes.codeHash, hash)).limit(1);
      if (!existing[0]) return { ok: false as const, error: "missing" as const };
      if (existing[0].consumedAt) return { ok: false as const, error: "replayed" as const };
      return { ok: false as const, error: "expired" as const };
    },
    async takeAuthToken(hash, expiresAt, now) {
      await orm.delete(authTokenUses).where(lt(authTokenUses.expiresAt, now));
      const inserted = await orm
        .insert(authTokenUses)
        .values({ tokenHash: hash, expiresAt })
        .onConflictDoNothing()
        .returning({ tokenHash: authTokenUses.tokenHash });
      return inserted.length > 0 ? "ok" : "replayed";
    },
    async deleteAccount(userId) {
      // Foreign keys cascade (migration 0003); codes are keyed by email, not user id.
      await orm.transaction(async (tx) => {
        const user = await tx.select({ email: users.email }).from(users).where(eq(users.id, userId)).limit(1);
        if (user[0]) {
          await tx.delete(emailCodes).where(eq(emailCodes.email, user[0].email));
          // The month an erased account spent stays with its mailbox (ronda 2, M1; migration 0008), without the
          // user: a new account with the same address continues the free month instead of starting it again.
          const month = ts(monthStart(new Date()));
          const mailboxHash = await mailboxKey(user[0].email);
          await tx.execute(sql`delete from deleted_usage where created_at < ${month}::timestamptz`);
          await tx.execute(sql`insert into deleted_usage (mailbox_hash, cost_usd_micros, created_at)
            select ${mailboxHash}, ${usageLedger.costUsdMicros}, ${usageLedger.createdAt} from ${usageLedger}
            where ${usageLedger.userId} = ${userId} and ${usageLedger.createdAt} >= ${month}::timestamptz and ${afterReset}`);
          // The waitlist is keyed by address, not user, so nothing cascades to it (ronda 2, B12).
          await tx.execute(sql`delete from waitlist where lower(email) = lower(${user[0].email})`);
        }
        await tx.delete(users).where(eq(users.id, userId));
      });
    },
    async adminCountUsers() {
      const rows = await orm.select({ n: sql<number>`count(*)`.mapWith(Number) }).from(users);
      return rows[0]?.n ?? 0;
    },
    async adminSignupsSince(since) {
      const day = sql<string>`to_char(${users.createdAt} at time zone 'UTC', 'YYYY-MM-DD')`;
      const rows = await orm
        .select({ day, count: sql<number>`count(*)`.mapWith(Number) })
        .from(users)
        .where(gte(users.createdAt, since))
        .groupBy(day)
        .orderBy(day);
      return rows.map((row) => ({ day: String(row.day), count: row.count }));
    },
    async adminUsageSince(since): Promise<AdminUsageRow[]> {
      const day = sql<string>`to_char(${usageLedger.createdAt} at time zone 'UTC', 'YYYY-MM-DD')`;
      const rows = await orm
        .select({
          day,
          userId: usageLedger.userId,
          kind: usageLedger.kind,
          model: usageLedger.model,
          requests: sql<number>`count(*)`.mapWith(Number),
          costUsdMicros: sql<number>`coalesce(sum(${usageLedger.costUsdMicros}), 0)`.mapWith(Number),
        })
        .from(usageLedger)
        .where(gte(usageLedger.createdAt, since))
        .groupBy(day, usageLedger.userId, usageLedger.kind, usageLedger.model);
      return rows.map((row) => ({ ...row, day: String(row.day) }));
    },
    async adminListSubscriptions() {
      const rows = await orm.select().from(subscriptions);
      return rows.map(mapSubscription);
    },
    async adminSearchUsers(query, limit) {
      const needle = query.trim().toLowerCase();
      const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(needle);
      // Escape LIKE wildcards so "_" and "%" in an address match literally.
      const pattern = `%${needle.replace(/[\\%_]/g, (ch) => `\\${ch}`)}%`;
      const where = !needle ? undefined : uuid ? or(eq(users.id, needle), ilike(users.email, pattern)) : ilike(users.email, pattern);
      const rows = await orm.select().from(users).where(where).orderBy(desc(users.createdAt)).limit(limit);
      return rows.map(mapUser);
    },
    async adminUsersByIds(ids) {
      if (ids.length === 0) return [];
      const rows = await orm.select().from(users).where(inArray(users.id, ids));
      return rows.map(mapUser);
    },
    async recordModelError(error) {
      await orm.execute(sql`insert into model_errors (id, user_id, kind, model, status, created_at)
        values (${error.id}, ${error.userId}, ${error.kind}, ${error.model}, ${error.status}, ${ts(error.createdAt)}::timestamptz)`);
    },
    async adminUsageBreakdown(since): Promise<AdminBreakdownRow[]> {
      const rows = await orm
        .select({
          area: usageLedger.area,
          step: usageLedger.step,
          route: usageLedger.route,
          kind: usageLedger.kind,
          requests: sql<number>`count(*)`.mapWith(Number),
          costUsdMicros: sql<number>`coalesce(sum(${usageLedger.costUsdMicros}), 0)`.mapWith(Number),
          promptTokens: sql<number>`coalesce(sum(${usageLedger.promptTokens}), 0)`.mapWith(Number),
          cachedTokens: sql<number>`coalesce(sum(${usageLedger.cachedTokens}), 0)`.mapWith(Number),
        })
        .from(usageLedger)
        .where(gte(usageLedger.createdAt, since))
        .groupBy(usageLedger.area, usageLedger.step, usageLedger.route, usageLedger.kind);
      return rows;
    },
    async adminErrorsSince(since) {
      const rows = (await orm.execute(sql`select to_char(created_at at time zone 'UTC', 'YYYY-MM-DD') as day, model, status, count(*)::int as count
        from model_errors where created_at >= ${ts(since)}::timestamptz group by 1, 2, 3`)) as unknown as Array<Record<string, unknown>>;
      return rows.map((row) => ({ day: String(row.day), model: String(row.model), status: Number(row.status), count: Number(row.count) }));
    },
    async addToWaitlist(entry) {
      const rows = (await orm.execute(sql`insert into waitlist (id, email, source, locale, created_at)
        values (${entry.id}, ${entry.email}, ${entry.source}, ${entry.locale}, ${ts(entry.createdAt)}::timestamptz)
        on conflict (email) do nothing returning id`)) as unknown as unknown[];
      return rows.length > 0 ? "added" : "exists";
    },
    async insertFeedback(feedback) {
      await orm.execute(sql`insert into feedback (id, user_id, message, rating, context, created_at)
        values (${feedback.id}, ${feedback.userId}, ${feedback.message}, ${feedback.rating}, ${feedback.context}, ${ts(feedback.createdAt)}::timestamptz)`);
    },
    async adminWaitlist(since, limit) {
      // One after another: the three reads are small, and the dashboard isn't latency-critical.
      const total = (await orm.execute(sql`select count(*)::int as n from waitlist`)) as unknown as Array<{ n: number }>;
      const byDay = (await orm.execute(sql`select to_char(created_at at time zone 'UTC', 'YYYY-MM-DD') as day, count(*)::int as count
          from waitlist where created_at >= ${ts(since)}::timestamptz group by 1 order by 1`)) as unknown as Array<{ day: string; count: number }>;
      const latest = (await orm.execute(sql`select id, email, source, locale, created_at from waitlist order by created_at desc limit ${limit}`)) as unknown as Array<Record<string, unknown>>;
      return {
        total: Number(total[0]?.n ?? 0),
        byDay: byDay.map((row) => ({ day: String(row.day), count: Number(row.count) })),
        latest: latest.map((row) => ({
          id: String(row.id), email: String(row.email), source: row.source == null ? null : String(row.source),
          locale: row.locale == null ? null : String(row.locale), createdAt: asDate(row.created_at),
        })),
      };
    },
    async adminListFeedback(limit) {
      const rows = (await orm.execute(sql`select f.id, f.user_id, f.message, f.rating, f.context, f.created_at, u.email
        from feedback f left join users u on u.id = f.user_id order by f.created_at desc limit ${limit}`)) as unknown as Array<Record<string, unknown>>;
      return rows.map((row) => ({
        id: String(row.id), userId: row.user_id == null ? null : String(row.user_id), message: String(row.message),
        rating: row.rating == null ? null : Number(row.rating), context: row.context == null ? null : String(row.context),
        createdAt: asDate(row.created_at), email: row.email == null ? null : String(row.email),
      }));
    },
    async insertReport(report) {
      await orm.execute(sql`insert into explanation_reports (id, user_id, kind, details, question, solution, subject, version, platform, created_at)
        values (${report.id}, ${report.userId}, ${report.kind}, ${report.details}, ${report.question}, ${report.solution}, ${report.subject},
          ${report.version}, ${report.platform}, ${ts(report.createdAt)}::timestamptz)`);
    },
    async adminListReports(resolved, limit) {
      const open = (await orm.execute(sql`select count(*)::int as n from explanation_reports where resolved_at is null`)) as unknown as Array<{ n: number }>;
      const rows = (await orm.execute(sql`select r.*, u.email from explanation_reports r left join users u on u.id = r.user_id
        where (r.resolved_at is not null) = ${resolved} order by r.created_at desc limit ${limit}`)) as unknown as Array<Record<string, unknown>>;
      return {
        open: Number(open[0]?.n ?? 0),
        reports: rows.map((row) => ({ ...mapReport(row), userId: String(row.user_id), email: row.email == null ? null : String(row.email) })),
      };
    },
    async adminResolveReport(id, at) {
      const rows = (await orm.execute(sql`update explanation_reports set resolved_at = ${at ? ts(at) : null}::timestamptz where id = ${id} returning id`)) as unknown as unknown[];
      return rows.length > 0;
    },
    async createPromoCode(code) {
      const rows = (await orm.execute(sql`insert into promo_codes (code, label, percent, months, paddle_discount_id, active, created_at)
        values (${code.code}, ${code.label}, ${code.percent}, ${code.months}, ${code.paddleDiscountId}, ${code.active}, ${ts(code.createdAt)}::timestamptz)
        on conflict (code) do nothing returning code`)) as unknown as unknown[];
      return rows.length > 0 ? "added" : "exists";
    },
    async findPromoCode(code) {
      const rows = (await orm.execute(sql`select * from promo_codes where code = ${code}`)) as unknown as Array<Record<string, unknown>>;
      return rows[0] ? mapPromo(rows[0]) : null;
    },
    async findPromoCodeByDiscount(discountId) {
      const rows = (await orm.execute(sql`select * from promo_codes where paddle_discount_id = ${discountId}`)) as unknown as Array<Record<string, unknown>>;
      return rows[0] ? mapPromo(rows[0]) : null;
    },
    async setPromoCodeActive(code, active) {
      await orm.execute(sql`update promo_codes set active = ${active} where code = ${code}`);
    },
    async recordPromoPayment(payment) {
      await orm.execute(sql`insert into promo_payments (transaction_id, code, user_id, total_cents, currency, created_at)
        values (${payment.transactionId}, ${payment.code}, ${payment.userId}, ${payment.totalCents}, ${payment.currency}, ${ts(payment.createdAt)}::timestamptz)
        on conflict (transaction_id) do nothing`);
    },
    async countPromoSignup(code, now) {
      await orm.execute(sql`insert into promo_signups (code, day, signups)
        select code, (${ts(now)}::timestamptz at time zone 'UTC')::date, 1 from promo_codes where code = ${code} and active
        on conflict (code, day) do update set signups = promo_signups.signups + 1`);
    },
    async adminPromoStats() {
      // The panel keeps working on a database where migration 0009 has not run yet.
      const [found] = (await orm.execute(sql`select to_regclass('promo_signups') is not null as ready`)) as unknown as Array<{ ready: boolean }>;
      const signups = found?.ready
        ? ((await orm.execute(sql`select code, sum(signups)::int as n from promo_signups group by 1`)) as unknown as Array<Record<string, unknown>>)
        : null;
      const codes = (await orm.execute(sql`select c.*,
          (select count(distinct coalesce(p.user_id::text, p.transaction_id))::int from promo_payments p where p.code = c.code) as customers,
          (select count(*)::int from promo_payments p where p.code = c.code) as payments
        from promo_codes c order by c.created_at desc`)) as unknown as Array<Record<string, unknown>>;
      const revenue = (await orm.execute(sql`select code, currency, sum(total_cents)::int as cents
        from promo_payments group by 1, 2 order by 2`)) as unknown as Array<Record<string, unknown>>;
      return codes.map((row) => ({
        ...mapPromo(row),
        signups: signups && Number(signups.find((r) => r.code === row.code)?.n ?? 0),
        customers: Number(row.customers ?? 0),
        payments: Number(row.payments ?? 0),
        revenue: revenue.filter((r) => r.code === row.code).map((r) => ({ currency: String(r.currency), cents: Number(r.cents) })),
      }));
    },
    async adminCostSince(since) {
      const rows = await orm
        .select({ total: sql<number>`coalesce(sum(${usageLedger.costUsdMicros}), 0)`.mapWith(Number) })
        .from(usageLedger)
        .where(gte(usageLedger.createdAt, since));
      return rows[0]?.total ?? 0;
    },
    async adminRecordAction(action) {
      await orm.execute(sql`insert into admin_actions (id, admin_user_id, target_user_id, action, detail, created_at)
        values (${action.id}, ${action.adminUserId}, ${action.targetUserId}, ${action.action}, ${JSON.stringify(action.detail)}::jsonb, ${ts(action.createdAt)}::timestamptz)`);
    },
    async adminListActions(targetUserId, limit): Promise<AdminAction[]> {
      const where = targetUserId == null ? sql`true` : sql`target_user_id = ${targetUserId}`;
      const rows = (await orm.execute(
        sql`select id, admin_user_id, target_user_id, action, detail, created_at from admin_actions where ${where} order by created_at desc limit ${limit}`,
      )) as unknown as Array<Record<string, unknown>>;
      return rows.map((row) => ({
        id: String(row.id),
        adminUserId: row.admin_user_id == null ? null : String(row.admin_user_id),
        targetUserId: row.target_user_id == null ? null : String(row.target_user_id),
        action: String(row.action),
        detail: (typeof row.detail === "string" ? JSON.parse(row.detail) : row.detail ?? {}) as Record<string, unknown>,
        createdAt: asDate(row.created_at),
      }));
    },
    async setQuotaReset(userId, at) {
      await orm.execute(sql`insert into quota_resets (user_id, reset_at) values (${userId}, ${ts(at)}::timestamptz)
        on conflict (user_id) do update set reset_at = excluded.reset_at`);
    },
    async adminRecentUsage(userId, limit) {
      const rows = await orm
        .select()
        .from(usageLedger)
        .where(eq(usageLedger.userId, userId))
        .orderBy(desc(usageLedger.createdAt))
        .limit(limit);
      return rows.map((row) => ({ ...row, kind: row.kind === "speech" ? "speech" as const : "chat" as const, costUsdMicros: Number(row.costUsdMicros) }));
    },
    async ping() {
      await orm.execute(sql`select 1`);
    },
    async listDevices(userId) {
      const rows = await orm.select().from(devices).where(eq(devices.userId, userId)).orderBy(desc(devices.lastSeenAt));
      return rows.map((row) => ({ id: row.id, userId: row.userId, name: row.name, createdAt: row.createdAt, lastSeenAt: row.lastSeenAt, revokedAt: row.revokedAt }));
    },
    async revokeDevice(userId, deviceId, at) {
      return orm.transaction(async (tx) => {
        const found = await tx
          .update(devices)
          .set({ revokedAt: sql`coalesce(${devices.revokedAt}, ${ts(at)}::timestamptz)` })
          .where(and(eq(devices.id, deviceId), eq(devices.userId, userId)))
          .returning({ id: devices.id });
        if (!found[0]) return false;
        await tx.update(sessions).set({ revokedAt: at }).where(and(eq(sessions.deviceId, deviceId), isNull(sessions.revokedAt)));
        return true;
      });
    },
    async isDeviceActive(deviceId) {
      const rows = await orm.select({ revokedAt: devices.revokedAt }).from(devices).where(eq(devices.id, deviceId)).limit(1);
      return !!rows[0] && rows[0].revokedAt == null;
    },
    async reserveUsage(entry, limits, now) {
      return orm.transaction(async (tx) => {
        // One lock per mailbox (or user): concurrent requests queue here, so two
        // requests can't both pass the check and overshoot the quota.
        const owner = await tx.select({ canonical: users.emailCanonical, email: users.email }).from(users).where(eq(users.id, entry.userId)).limit(1);
        const mailbox = owner[0]?.canonical ?? canonicalEmail(owner[0]?.email ?? entry.userId);
        const lockKey = limits.perMailbox ? `mailbox:${mailbox}` : `user:${entry.userId}`;
        await tx.execute(sql`select pg_advisory_xact_lock(hashtext(${lockKey}))`);
        const scope = limits.perMailbox
          ? sql`${usageLedger.userId} in (select ${users.id} from ${users} where ${users.emailCanonical} = ${mailbox})`
          : sql`${usageLedger.userId} = ${entry.userId}`;
        const rows = await tx
          .select({
            dailyRequests: sql<number>`count(*) filter (where ${usageLedger.createdAt} >= ${ts(dayStart(now))})`.mapWith(Number),
            dailyCost: sql<number>`coalesce(sum(${usageLedger.costUsdMicros}) filter (where ${usageLedger.createdAt} >= ${ts(dayStart(now))}), 0)`.mapWith(Number),
            weeklyCost: sql<number>`coalesce(sum(${usageLedger.costUsdMicros}) filter (where ${usageLedger.createdAt} >= ${ts(weekStart(now))}), 0)`.mapWith(Number),
            monthlyCost: sql<number>`coalesce(sum(${usageLedger.costUsdMicros}), 0)`.mapWith(Number),
          })
          .from(usageLedger)
          .where(and(scope, gte(usageLedger.createdAt, monthStart(now)), afterReset));
        const totals = rows[0] ?? { dailyRequests: 0, dailyCost: 0, weeklyCost: 0, monthlyCost: 0 };
        if (limits.perMailbox && owner[0]) {
          // What erased accounts of this mailbox spent this month (ronda 2, M1; migration 0008).
          const day = ts(dayStart(now));
          const week = ts(weekStart(now));
          const erased = (await tx.execute(sql`select
              count(*) filter (where created_at >= ${day}::timestamptz) as daily_requests,
              coalesce(sum(cost_usd_micros) filter (where created_at >= ${day}::timestamptz), 0) as daily_cost,
              coalesce(sum(cost_usd_micros) filter (where created_at >= ${week}::timestamptz), 0) as weekly_cost,
              coalesce(sum(cost_usd_micros), 0) as monthly_cost
            from deleted_usage where mailbox_hash = ${await mailboxKey(owner[0].email)} and created_at >= ${ts(monthStart(now))}::timestamptz`)) as unknown as Array<Record<string, string | number>>;
          const extra = erased[0];
          if (extra) {
            totals.dailyRequests += Number(extra.daily_requests);
            totals.dailyCost += Number(extra.daily_cost);
            totals.weeklyCost += Number(extra.weekly_cost);
            totals.monthlyCost += Number(extra.monthly_cost);
          }
        }
        const next = entry.costUsdMicros;
        if (totals.dailyCost + next > costCap(limits.dailyCostMicros, limits.continuation)) return "quota_daily";
        if (limits.weeklyCostMicros != null && totals.weeklyCost + next > costCap(limits.weeklyCostMicros, limits.continuation)) {
          return "quota_weekly";
        }
        if (totals.monthlyCost + next > costCap(limits.monthlyCostMicros, limits.continuation)) return "quota_monthly";
        if (totals.dailyRequests >= limits.dailyRequestBackstop) return "quota_daily";
        await tx.insert(usageLedger).values(entry);
        return null;
      });
    },
    async claimPaddleEvent(eventId, type, at) {
      const inserted = await orm
        .insert(paddleEvents)
        .values({ eventId, type, receivedAt: at })
        .onConflictDoNothing()
        .returning({ eventId: paddleEvents.eventId });
      return inserted.length > 0;
    },
    async finishPaddleEvent(eventId, at) {
      await orm.update(paddleEvents).set({ processedAt: at }).where(eq(paddleEvents.eventId, eventId));
    },
    async releasePaddleEvent(eventId) {
      await orm.delete(paddleEvents).where(and(eq(paddleEvents.eventId, eventId), isNull(paddleEvents.processedAt)));
    },
    async recordConsent(consent) {
      await orm.execute(sql`insert into consents (id, user_id, document, version, accepted_at)
        values (${consent.id}, ${consent.userId}, ${consent.document}, ${consent.version}, ${ts(consent.acceptedAt)})
        on conflict (user_id, document, version) do nothing`);
    },
    async listConsents(userId) {
      const rows = (await orm.execute(sql`select id, user_id, document, version, accepted_at from consents where user_id = ${userId} order by accepted_at`)) as unknown as Array<Record<string, unknown>>;
      return rows.map(mapConsent);
    },
    async putMemoryBlob(blob, expectedVersion) {
      // Optimistic concurrency in one statement: insert when new, update only when the
      // stored version is the one the device last saw.
      const rows = (await orm.execute(sql`insert into memory_blobs (user_id, blob_id, version, key_version, nonce, ciphertext, device_id, updated_at)
        select ${blob.userId}::uuid, ${blob.blobId}, 1, ${blob.keyVersion}::integer, ${blob.nonce}, ${blob.ciphertext}, ${blob.deviceId}::uuid, ${ts(blob.updatedAt)}::timestamptz
        where ${expectedVersion}::bigint = 0
        on conflict (user_id, blob_id) do update set
          version = memory_blobs.version + 1, key_version = excluded.key_version, nonce = excluded.nonce,
          ciphertext = excluded.ciphertext, device_id = excluded.device_id, updated_at = excluded.updated_at
        where memory_blobs.version = ${expectedVersion}
        returning version`)) as unknown as Array<{ version: string | number }>;
      if (rows[0]) return { ok: true as const, version: Number(rows[0].version) };
      if (expectedVersion !== 0) {
        const updated = (await orm.execute(sql`update memory_blobs set version = version + 1, key_version = ${blob.keyVersion},
          nonce = ${blob.nonce}, ciphertext = ${blob.ciphertext}, device_id = ${blob.deviceId}, updated_at = ${ts(blob.updatedAt)}
          where user_id = ${blob.userId} and blob_id = ${blob.blobId} and version = ${expectedVersion}
          returning version`)) as unknown as Array<{ version: string | number }>;
        if (updated[0]) return { ok: true as const, version: Number(updated[0].version) };
      }
      const current = (await orm.execute(sql`select version from memory_blobs where user_id = ${blob.userId} and blob_id = ${blob.blobId}`)) as unknown as Array<{ version: string | number }>;
      return { ok: false as const, currentVersion: current[0] ? Number(current[0].version) : 0 };
    },
    async listMemoryBlobs(userId, since) {
      const rows = (await orm.execute(
        since
          ? sql`select * from memory_blobs where user_id = ${userId} and updated_at > ${since ? ts(since) : null} order by updated_at`
          : sql`select * from memory_blobs where user_id = ${userId} order by updated_at`,
      )) as unknown as Array<Record<string, unknown>>;
      return rows.map(mapBlob);
    },
    async putDeviceKey(key) {
      await orm.execute(sql`insert into memory_device_keys (device_id, user_id, key_version, public_key, wrapped_key, created_at)
        values (${key.deviceId}, ${key.userId}, ${key.keyVersion}, ${key.publicKey}, ${key.wrappedKey}, ${ts(key.createdAt)})
        on conflict (device_id, key_version) do update set public_key = excluded.public_key, wrapped_key = excluded.wrapped_key
        where memory_device_keys.user_id = excluded.user_id`);
    },
    async listDeviceKeys(userId) {
      const rows = (await orm.execute(sql`select * from memory_device_keys where user_id = ${userId} order by created_at`)) as unknown as Array<Record<string, unknown>>;
      return rows.map(mapKey);
    },
    async exportUser(userId): Promise<UserExport | null> {
      const found = await orm.select().from(users).where(eq(users.id, userId)).limit(1);
      if (!found[0]) return null;
      const ids = await orm.select().from(identities).where(eq(identities.userId, userId));
      const sess = await orm.select().from(sessions).where(eq(sessions.userId, userId));
      const web = await orm.select().from(webSessions).where(eq(webSessions.userId, userId));
      const sub = await orm.select().from(subscriptions).where(eq(subscriptions.userId, userId)).limit(1);
      const usage = await orm.select().from(usageLedger).where(eq(usageLedger.userId, userId));
      return {
        user: mapUser(found[0]),
        identities: ids.map((row) => { const { userId: _u, ...rest } = mapIdentity(row); return rest; }),
        devices: await this.listDevices(userId),
        sessions: sess.map((row) => ({ id: row.id, deviceId: row.deviceId, createdAt: row.createdAt, expiresAt: row.expiresAt, revokedAt: row.revokedAt })),
        webSessions: web.map((row) => ({ id: row.id, createdAt: row.createdAt, expiresAt: row.expiresAt, revokedAt: row.revokedAt })),
        subscription: sub[0] ? mapSubscription(sub[0]) : null,
        usage: usage.map((row) => ({ ...row, kind: row.kind === "speech" ? "speech" : "chat", costUsdMicros: Number(row.costUsdMicros) })),
        consents: await this.listConsents(userId),
        memoryBlobs: await this.listMemoryBlobs(userId, null),
        memoryDeviceKeys: await this.listDeviceKeys(userId),
        feedback: (
          (await orm.execute(sql`select id, message, rating, context, created_at from feedback where user_id = ${userId} order by created_at`)) as unknown as Array<Record<string, unknown>>
        ).map((row) => ({
          id: String(row.id),
          message: String(row.message),
          rating: row.rating == null ? null : Number(row.rating),
          context: row.context == null ? null : String(row.context),
          createdAt: new Date(row.created_at as string | Date),
        })),
        reports: (
          (await orm.execute(sql`select * from explanation_reports where user_id = ${userId} order by created_at`)) as unknown as Array<Record<string, unknown>>
        ).map(mapReport),
        waitlist: (
          (await orm.execute(sql`select email, source, locale, created_at from waitlist where lower(email) = lower(${found[0].email})`)) as unknown as Array<Record<string, unknown>>
        ).map((row) => ({
          email: String(row.email),
          source: row.source == null ? null : String(row.source),
          locale: row.locale == null ? null : String(row.locale),
          createdAt: new Date(row.created_at as string | Date),
        })),
      };
    },
  };
}

function mapUser(row: typeof users.$inferSelect): User {
  return { id: row.id, email: row.email, displayName: row.displayName, createdAt: row.createdAt };
}

function mapIdentity(row: typeof identities.$inferSelect): Identity {
  const provider: IdentityProvider = row.provider === "apple" || row.provider === "google" || row.provider === "email" ? row.provider : "email";
  return { id: row.id, userId: row.userId, provider, subject: row.subject, email: row.email, createdAt: row.createdAt };
}

function mapAppCode(row: typeof appCodes.$inferSelect): AppCode {
  return {
    codeHash: row.codeHash,
    userId: row.userId,
    codeChallenge: row.codeChallenge,
    redirectUri: row.redirectUri,
    expiresAt: row.expiresAt,
    consumedAt: row.consumedAt,
  };
}

function mapSubscription(row: typeof subscriptions.$inferSelect): Subscription {
  const interval: BillingInterval | null = row.interval === "year" || row.interval === "month" ? row.interval : null;
  return {
    userId: row.userId,
    // "paid" is the single plan before Plus and Pro existed; it maps to Plus.
    plan: row.plan === "pro" ? "pro" : row.plan === "plus" || row.plan === "paid" ? "plus" : "free",
    status: row.status,
    interval,
    paddleCustomerId: row.paddleCustomerId,
    paddleSubscriptionId: row.paddleSubscriptionId,
    currentPeriodEnd: row.currentPeriodEnd,
    updatedAt: row.updatedAt,
  };
}

function mapPromo(row: Record<string, unknown>): PromoCode {
  return {
    code: String(row.code),
    label: String(row.label),
    percent: Number(row.percent),
    months: row.months == null ? null : Number(row.months),
    paddleDiscountId: row.paddle_discount_id == null ? null : String(row.paddle_discount_id),
    active: row.active === true || row.active === "t",
    createdAt: asDate(row.created_at),
  };
}

function asDate(value: unknown): Date {
  return value instanceof Date ? value : new Date(String(value));
}

function mapConsent(row: Record<string, unknown>): Consent {
  const document: ConsentDocument = row.document === "privacy" ? "privacy" : "terms";
  return { id: String(row.id), userId: String(row.user_id), document, version: String(row.version), acceptedAt: asDate(row.accepted_at) };
}

function mapBlob(row: Record<string, unknown>): MemoryBlob {
  return {
    userId: String(row.user_id),
    blobId: String(row.blob_id),
    version: Number(row.version),
    keyVersion: Number(row.key_version),
    nonce: String(row.nonce),
    ciphertext: String(row.ciphertext),
    deviceId: row.device_id == null ? null : String(row.device_id),
    updatedAt: asDate(row.updated_at),
  };
}

function mapKey(row: Record<string, unknown>): MemoryDeviceKey {
  return {
    deviceId: String(row.device_id),
    userId: String(row.user_id),
    keyVersion: Number(row.key_version),
    publicKey: String(row.public_key),
    wrappedKey: row.wrapped_key == null ? null : String(row.wrapped_key),
    createdAt: asDate(row.created_at),
  };
}

function mapReport(row: Record<string, unknown>): Omit<ExplanationReport, "userId"> {
  const text = (value: unknown) => (value == null ? null : String(value));
  return {
    id: String(row.id),
    kind: String(row.kind) as ExplanationReport["kind"],
    details: text(row.details),
    question: String(row.question),
    solution: String(row.solution),
    subject: text(row.subject),
    version: text(row.version),
    platform: text(row.platform),
    createdAt: new Date(row.created_at as string | Date),
    resolvedAt: row.resolved_at == null ? null : new Date(row.resolved_at as string | Date),
  };
}
