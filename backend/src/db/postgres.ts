import { and, desc, eq, gt, gte, isNull, lt, or, sql } from "drizzle-orm";
import { drizzle } from "drizzle-orm/postgres-js";
import postgres from "postgres";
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
  AppCode,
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
      await orm.insert(users).values(user);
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
    async incrementCodeAttempts(id) {
      const rows = await orm
        .update(emailCodes)
        .set({ attempts: sql`${emailCodes.attempts} + 1` })
        .where(eq(emailCodes.id, id))
        .returning({ attempts: emailCodes.attempts });
      return rows[0]?.attempts ?? 0;
    },
    async consumeCode(id, at) {
      await orm.update(emailCodes).set({ consumedAt: at }).where(eq(emailCodes.id, id));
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
          createdAt: usageLedger.createdAt,
          cost: usageLedger.costUsdMicros,
        })
        .from(usageLedger)
        .where(and(eq(usageLedger.userId, userId), gte(usageLedger.createdAt, monthStart(now))));
      const day = dayStart(now).getTime();
      let dailyRequests = 0;
      let monthlyCostMicros = 0;
      for (const row of rows) {
        monthlyCostMicros += row.cost;
        if (row.createdAt.getTime() >= day) dailyRequests += 1;
      }
      return { dailyRequests, monthlyRequests: rows.length, monthlyCostMicros };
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
      const user = await orm.select({ email: users.email }).from(users).where(eq(users.id, userId)).limit(1);
      await orm.transaction(async (tx) => {
        await tx.delete(usageLedger).where(eq(usageLedger.userId, userId));
        await tx.delete(sessions).where(eq(sessions.userId, userId));
        await tx.delete(webSessions).where(eq(webSessions.userId, userId));
        await tx.delete(appCodes).where(eq(appCodes.userId, userId));
        await tx.delete(identities).where(eq(identities.userId, userId));
        await tx.delete(devices).where(eq(devices.userId, userId));
        await tx.delete(subscriptions).where(eq(subscriptions.userId, userId));
        if (user[0]) await tx.delete(emailCodes).where(eq(emailCodes.email, user[0].email));
        await tx.delete(users).where(eq(users.id, userId));
      });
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
    plan: row.plan === "paid" ? "paid" : "free",
    status: row.status,
    interval,
    paddleCustomerId: row.paddleCustomerId,
    paddleSubscriptionId: row.paddleSubscriptionId,
    currentPeriodEnd: row.currentPeriodEnd,
    updatedAt: row.updatedAt,
  };
}
