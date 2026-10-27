import type {
  AppCode,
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

/** In-process store for tests and for `wrangler dev` before Neon exists. */
export class MemoryRepo implements Repo {
  users: User[] = [];
  codes: EmailCode[] = [];
  devices: Device[] = [];
  sessions: Session[] = [];
  subscriptions: Subscription[] = [];
  usage: UsageEntry[] = [];
  events = new Map<string, string>();
  identities: Identity[] = [];
  webSessions: WebSession[] = [];
  oauthStates = new Map<string, OAuthState>();
  appCodes: AppCode[] = [];
  authTokenUses = new Map<string, Date>();

  reset(): void {
    this.users = [];
    this.codes = [];
    this.devices = [];
    this.sessions = [];
    this.subscriptions = [];
    this.usage = [];
    this.events.clear();
    this.identities = [];
    this.webSessions = [];
    this.oauthStates.clear();
    this.appCodes = [];
    this.authTokenUses.clear();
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

  async incrementCodeAttempts(id: string): Promise<number> {
    const code = this.codes.find((row) => row.id === id);
    if (!code) return 0;
    code.attempts += 1;
    return code.attempts;
  }

  async consumeCode(id: string, at: Date): Promise<void> {
    const code = this.codes.find((row) => row.id === id);
    if (code) code.consumedAt = at;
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
    const month = monthStart(now).getTime();
    let dailyRequests = 0;
    let monthlyRequests = 0;
    let monthlyCostMicros = 0;
    for (const entry of this.usage) {
      if (entry.userId !== userId) continue;
      const stamp = entry.createdAt.getTime();
      if (stamp >= month) {
        monthlyRequests += 1;
        monthlyCostMicros += entry.costUsdMicros;
      }
      if (stamp >= day) dailyRequests += 1;
    }
    return { dailyRequests, monthlyRequests, monthlyCostMicros };
  }

  async insertUsage(entry: UsageEntry): Promise<void> {
    this.usage.push(entry);
  }

  async updateUsage(id: string, fields: { promptTokens: number; completionTokens: number; costUsdMicros: number }): Promise<void> {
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
    this.users = this.users.filter((row) => row.id !== userId);
    this.devices = this.devices.filter((row) => row.userId !== userId);
    this.sessions = this.sessions.filter((row) => row.userId !== userId);
    this.subscriptions = this.subscriptions.filter((row) => row.userId !== userId);
    this.usage = this.usage.filter((row) => row.userId !== userId);
    this.identities = this.identities.filter((row) => row.userId !== userId);
    this.webSessions = this.webSessions.filter((row) => row.userId !== userId);
    this.appCodes = this.appCodes.filter((row) => row.userId !== userId);
    if (user) this.codes = this.codes.filter((row) => row.email !== user.email);
  }
}

let memory: MemoryRepo | undefined;

export function sharedMemory(): MemoryRepo {
  memory ??= new MemoryRepo();
  return memory;
}
