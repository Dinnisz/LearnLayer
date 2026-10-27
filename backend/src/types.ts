export interface Env {
  ENVIRONMENT: string;
  DB_DRIVER?: string;
  AUTH_SECRET?: string;
  OPENROUTER_API_KEY?: string;
  RESEND_API_KEY?: string;
  RESEND_FROM?: string;
  PADDLE_API_KEY?: string;
  PADDLE_WEBHOOK_SECRET?: string;
  PADDLE_API_BASE?: string;
  PADDLE_PRICE_MONTHLY?: string;
  PADDLE_PRICE_YEARLY?: string;
  PAID_MONTHLY_CENTS?: string;
  PAID_YEARLY_CENTS?: string;
  FREE_DAILY_REQUESTS?: string;
  FREE_MONTHLY_REQUESTS?: string;
  FREE_MONTHLY_COST_MICROS?: string;
  PAID_DAILY_REQUESTS?: string;
  PAID_MONTHLY_REQUESTS?: string;
  PAID_MONTHLY_COST_MICROS?: string;
  SPEND_KILL_MICROS?: string;
  SPEND_KILL_SWITCH?: string;
  RATE_USER_PER_MINUTE?: string;
  RATE_IP_PER_MINUTE?: string;
  AUTH_PER_HOUR?: string;
  HYPERDRIVE?: { connectionString: string };
  GATE: DurableObjectNamespace;
}

export type PlanId = "free" | "paid";
export type BillingInterval = "month" | "year";
export type Area = "math" | "physicsChemistry" | "biologyGeology" | "reading" | "other";
export type SolverRoute = "fast" | "strong";

export interface User {
  id: string;
  email: string;
  createdAt: Date;
}

export interface EmailCode {
  id: string;
  email: string;
  codeHash: string;
  expiresAt: Date;
  attempts: number;
  consumedAt: Date | null;
  createdAt: Date;
}

export interface Device {
  id: string;
  userId: string;
  name: string;
  createdAt: Date;
  lastSeenAt: Date;
}

export interface Session {
  id: string;
  userId: string;
  deviceId: string;
  refreshHash: string;
  expiresAt: Date;
  revokedAt: Date | null;
  createdAt: Date;
}

export interface Subscription {
  userId: string;
  plan: PlanId;
  status: string;
  interval: BillingInterval | null;
  paddleCustomerId: string | null;
  paddleSubscriptionId: string | null;
  currentPeriodEnd: Date | null;
  updatedAt: Date;
}

export interface UsageEntry {
  id: string;
  userId: string;
  requestId: string;
  kind: "chat" | "speech";
  model: string;
  promptTokens: number;
  completionTokens: number;
  costUsdMicros: number;
  createdAt: Date;
}

export interface UsageTotals {
  dailyRequests: number;
  monthlyRequests: number;
  monthlyCostMicros: number;
}

export interface Repo {
  findUserByEmail(email: string): Promise<User | null>;
  findUserById(id: string): Promise<User | null>;
  insertUser(user: User): Promise<void>;
  latestLiveCode(email: string, now: Date): Promise<EmailCode | null>;
  insertCode(code: EmailCode): Promise<void>;
  incrementCodeAttempts(id: string): Promise<number>;
  consumeCode(id: string, at: Date): Promise<void>;
  insertDevice(device: Device): Promise<void>;
  touchDevice(id: string, at: Date): Promise<void>;
  insertSession(session: Session): Promise<void>;
  findSessionByHash(hash: string): Promise<Session | null>;
  revokeSession(id: string, at: Date): Promise<void>;
  getSubscription(userId: string): Promise<Subscription | null>;
  upsertSubscription(sub: Subscription): Promise<void>;
  findUserIdByPaddleCustomer(customerId: string): Promise<string | null>;
  usageTotals(userId: string, now: Date): Promise<UsageTotals>;
  insertUsage(entry: UsageEntry): Promise<void>;
  updateUsage(id: string, fields: { promptTokens: number; completionTokens: number; costUsdMicros: number }): Promise<void>;
  deleteUsage(id: string): Promise<void>;
  hasPaddleEvent(eventId: string): Promise<boolean>;
  recordPaddleEvent(eventId: string, type: string, at: Date): Promise<boolean>;
}
