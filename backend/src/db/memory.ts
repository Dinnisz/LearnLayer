import type { Device, EmailCode, Repo, Session, Subscription, UsageEntry, UsageTotals, User } from "../types";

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

  reset(): void {
    this.users = [];
    this.codes = [];
    this.devices = [];
    this.sessions = [];
    this.subscriptions = [];
    this.usage = [];
    this.events.clear();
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
}

let memory: MemoryRepo | undefined;

export function sharedMemory(): MemoryRepo {
  memory ??= new MemoryRepo();
  return memory;
}
