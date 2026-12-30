export interface Env {
  ENVIRONMENT: string;
  DB_DRIVER?: string;
  AUTH_SECRET?: string;
  OPENROUTER_API_KEY?: string;
  /**
   * "allow" stops the proxy from asking OpenRouter for providers that neither keep nor train on prompts. Anything
   * else (the default) sends provider.data_collection = "deny" on every chat request.
   */
  OPENROUTER_DATA_COLLECTION?: string;
  RESEND_API_KEY?: string;
  RESEND_FROM?: string;
  PADDLE_API_KEY?: string;
  PADDLE_WEBHOOK_SECRET?: string;
  PADDLE_API_BASE?: string;
  /** "1" lets the server use live Paddle (real payments). Anything else: sandbox only. */
  PADDLE_LIVE?: string;
  /** EUR / EU tax-inclusive (tax_mode internal). */
  PADDLE_PRICE_MONTHLY?: string;
  PADDLE_PRICE_YEARLY?: string;
  /** Pro EUR prices. PADDLE_PRICE_MONTHLY / PADDLE_PRICE_YEARLY are Plus EUR. */
  PADDLE_PRICE_PRO_MONTHLY?: string;
  PADDLE_PRICE_PRO_YEARLY?: string;
  /** USD tax-exclusive (tax_mode external). */
  PADDLE_PRICE_USD_MONTHLY?: string;
  PADDLE_PRICE_USD_YEARLY?: string;
  PADDLE_PRICE_USD_PRO_MONTHLY?: string;
  PADDLE_PRICE_USD_PRO_YEARLY?: string;
  /** GBP for the UK, VAT-inclusive (tax_mode internal). Empty: the UK pays in USD. */
  PADDLE_PRICE_GBP_MONTHLY?: string;
  PADDLE_PRICE_GBP_YEARLY?: string;
  PADDLE_PRICE_GBP_PRO_MONTHLY?: string;
  PADDLE_PRICE_GBP_PRO_YEARLY?: string;
  /** Public Paddle.js client-side token (not a secret). */
  PADDLE_CLIENT_TOKEN?: string;
  PRO_MONTHLY_CENTS?: string;
  PRO_YEARLY_CENTS?: string;
  PAID_MONTHLY_CENTS?: string;
  PAID_YEARLY_CENTS?: string;
  PAID_USD_MONTHLY_CENTS?: string;
  PAID_GBP_MONTHLY_CENTS?: string;
  PAID_GBP_YEARLY_CENTS?: string;
  PRO_GBP_MONTHLY_CENTS?: string;
  PRO_GBP_YEARLY_CENTS?: string;
  PAID_USD_YEARLY_CENTS?: string;
  PRO_USD_MONTHLY_CENTS?: string;
  PRO_USD_YEARLY_CENTS?: string;
  FREE_DAILY_COST_MICROS?: string;
  FREE_WEEKLY_COST_MICROS?: string;
  FREE_MONTHLY_COST_MICROS?: string;
  FREE_DAILY_REQUEST_BACKSTOP?: string;
  PAID_DAILY_COST_MICROS?: string;
  PAID_WEEKLY_COST_MICROS?: string;
  PAID_MONTHLY_COST_MICROS?: string;
  PAID_DAILY_REQUEST_BACKSTOP?: string;
  PRO_DAILY_COST_MICROS?: string;
  PRO_WEEKLY_COST_MICROS?: string;
  /** Share of the week one UTC day may use (default 0.4). */
  DAILY_SHARE_OF_WEEK?: string;
  PRO_MONTHLY_COST_MICROS?: string;
  PRO_DAILY_REQUEST_BACKSTOP?: string;
  /** @deprecated Request quotas replaced by cost windows; kept so old bindings still parse. */
  FREE_DAILY_REQUESTS?: string;
  FREE_MONTHLY_REQUESTS?: string;
  PAID_DAILY_REQUESTS?: string;
  PAID_MONTHLY_REQUESTS?: string;
  PRO_DAILY_REQUESTS?: string;
  PRO_MONTHLY_REQUESTS?: string;
  SPEND_KILL_MICROS?: string;
  SPEND_KILL_SWITCH?: string;
  RATE_USER_PER_MINUTE?: string;
  RATE_IP_PER_MINUTE?: string;
  AUTH_PER_HOUR?: string;
  AUTH_IP_PER_HOUR?: string;
  SITE_ORIGIN?: string;
  GOOGLE_CLIENT_ID?: string;
  GOOGLE_CLIENT_SECRET?: string;
  APPLE_SERVICES_ID?: string;
  APPLE_BUNDLE_ID?: string;
  APPLE_TEAM_ID?: string;
  APP_REDIRECT_URI?: string;
  DOWNLOAD_URL?: string;
  ALERT_WEBHOOK_URL?: string;
  /** Comma-separated emails that may open /admin. Empty = nobody. */
  ADMIN_EMAILS?: string;
  /** VAT rate inside EUR prices, for net revenue in the admin panel (default 0.23). */
  ADMIN_VAT_RATE?: string;
  /** Paddle's fee: percent of the gross price plus a fixed amount in cents (defaults 5 and 50). */
  ADMIN_PADDLE_FEE_PERCENT?: string;
  ADMIN_PADDLE_FEE_FIXED_CENTS?: string;
  /** EUR per USD, to compare model cost (USD) with revenue (EUR). Default 0.86. */
  ADMIN_USD_TO_EUR?: string;
  /** Email the admins when today's model spend passes this (USD micros, default 20 USD). */
  ALERT_DAILY_COST_MICROS?: string;
  /** Email the admins when the last hour's spend passes this (USD micros, default 5 USD). */
  ALERT_HOURLY_COST_MICROS?: string;
  TERMS_VERSION?: string;
  PRIVACY_VERSION?: string;
  HYPERDRIVE?: { connectionString: string };
  GATE: DurableObjectNamespace;
  ASSETS?: Fetcher;
}

export type PlanId = "free" | "plus" | "pro";
export type PaidPlanId = "plus" | "pro";
export type BillingInterval = "month" | "year";
export type Area = "math" | "physicsChemistry" | "biologyGeology" | "reading" | "other";
export type SolverRoute = "fast" | "strong";

export interface User {
  id: string;
  email: string;
  displayName: string | null;
  createdAt: Date;
}

export type IdentityProvider = "apple" | "google" | "email";

export interface Identity {
  id: string;
  userId: string;
  provider: IdentityProvider;
  subject: string;
  email: string | null;
  createdAt: Date;
}

export interface WebSession {
  id: string;
  userId: string;
  secretHash: string;
  csrfToken: string;
  expiresAt: Date;
  revokedAt: Date | null;
  createdAt: Date;
}

export interface OAuthState {
  stateHash: string;
  provider: "apple" | "google";
  nonce: string;
  codeVerifier: string | null;
  codeChallenge: string | null;
  appRedirect: string | null;
  appState: string | null;
  nextPath: string | null;
  lang: string | null;
  expiresAt: Date;
}

export interface AppCode {
  codeHash: string;
  userId: string;
  codeChallenge: string;
  redirectUri: string;
  expiresAt: Date;
  consumedAt: Date | null;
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
  revokedAt?: Date | null;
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
  /** What the call was for (sent by the app as X-LearnLayer-* headers). Older rows have none. */
  area?: string | null;
  route?: string | null;
  step?: string | null;
  continuation?: boolean;
  /** Prompt tokens OpenRouter served from the provider's prompt cache. */
  cachedTokens?: number;
}

export type UsageStep = "explain" | "hint" | "attempt" | "solution" | "other";

export interface ModelError {
  id: string;
  userId: string | null;
  kind: "chat" | "speech";
  model: string;
  status: number;
  createdAt: Date;
}

/** Usage grouped by what it was for. */
export interface AdminBreakdownRow {
  area: string | null;
  step: string | null;
  route: string | null;
  kind: string;
  requests: number;
  costUsdMicros: number;
  promptTokens: number;
  cachedTokens: number;
}

export interface UsageTotals {
  dailyRequests: number;
  monthlyRequests: number;
  dailyCostMicros: number;
  weeklyCostMicros: number;
  monthlyCostMicros: number;
}

export interface QuotaLimits {
  dailyCostMicros: number;
  weeklyCostMicros: number | null;
  monthlyCostMicros: number;
  /** Abuse backstop on request count; not shown in the product UI. */
  dailyRequestBackstop: number;
  /**
   * A call that continues an explanation already under way may pass the cost
   * caps by 10%. A brand-new explanation is blocked at 100%.
   */
  continuation?: boolean;
  /** Free accounts share one quota per mailbox (alias-normalised email). */
  perMailbox: boolean;
}

export type ConsentDocument = "terms" | "privacy";

export interface Consent {
  id: string;
  userId: string;
  document: ConsentDocument;
  version: string;
  acceptedAt: Date;
}

export interface MemoryBlob {
  userId: string;
  blobId: string;
  version: number;
  keyVersion: number;
  nonce: string;
  ciphertext: string;
  deviceId: string | null;
  updatedAt: Date;
}

export interface MemoryDeviceKey {
  deviceId: string;
  userId: string;
  keyVersion: number;
  publicKey: string;
  wrappedKey: string | null;
  createdAt: Date;
}

export type PutBlobResult = { ok: true; version: number } | { ok: false; currentVersion: number };

/** One row per UTC day, user, kind and model. What the admin panel aggregates. */
export interface AdminUsageRow {
  day: string;
  userId: string;
  kind: string;
  model: string;
  requests: number;
  costUsdMicros: number;
}

export interface AdminAction {
  id: string;
  adminUserId: string | null;
  targetUserId: string | null;
  action: string;
  detail: Record<string, unknown>;
  createdAt: Date;
}

export interface WaitlistEntry {
  id: string;
  email: string;
  source: string | null;
  locale: string | null;
  createdAt: Date;
}

export interface Feedback {
  id: string;
  userId: string | null;
  message: string;
  rating: number | null;
  context: string | null;
  createdAt: Date;
}

export type ReportKind = "wrong_answer" | "misread" | "unclear" | "figure" | "inappropriate" | "other";

/** A problem a student reported in an explanation, with the exercise and the solution shown. */
export interface ExplanationReport {
  id: string;
  userId: string;
  kind: ReportKind;
  details: string | null;
  question: string;
  solution: string;
  subject: string | null;
  version: string | null;
  platform: string | null;
  createdAt: Date;
  resolvedAt: Date | null;
}

export interface PromoCode {
  code: string;
  label: string;
  percent: number;
  /** How many billing periods the discount lasts; null means every payment. */
  months: number | null;
  paddleDiscountId: string | null;
  active: boolean;
  createdAt: Date;
}

export interface PromoPayment {
  transactionId: string;
  code: string;
  userId: string | null;
  totalCents: number;
  currency: string;
  createdAt: Date;
}

export interface PromoStats extends PromoCode {
  /** Accounts created with the code; null while migration 0009 is missing. */
  signups: number | null;
  customers: number;
  payments: number;
  revenue: Array<{ currency: string; cents: number }>;
}

export interface Repo {
  /** Admin panel reads. Never called from a user's own routes. */
  adminCountUsers(): Promise<number>;
  adminSignupsSince(since: Date): Promise<Array<{ day: string; count: number }>>;
  adminUsageSince(since: Date): Promise<AdminUsageRow[]>;
  adminListSubscriptions(): Promise<Subscription[]>;
  adminSearchUsers(query: string, limit: number): Promise<User[]>;
  adminUsersByIds(ids: string[]): Promise<User[]>;
  adminRecentUsage(userId: string, limit: number): Promise<UsageEntry[]>;
  adminCostSince(since: Date): Promise<number>;
  addToWaitlist(entry: WaitlistEntry): Promise<"added" | "exists">;
  insertFeedback(feedback: Feedback): Promise<void>;
  adminWaitlist(since: Date, limit: number): Promise<{ total: number; byDay: Array<{ day: string; count: number }>; latest: WaitlistEntry[] }>;
  adminListFeedback(limit: number): Promise<Array<Feedback & { email: string | null }>>;
  insertReport(report: ExplanationReport): Promise<void>;
  /** The newest reports, open or resolved, with the student's email, and how many are open in all. */
  adminListReports(resolved: boolean, limit: number): Promise<{ open: number; reports: Array<ExplanationReport & { email: string | null }> }>;
  /** False when no report has that id. */
  adminResolveReport(id: string, at: Date | null): Promise<boolean>;
  createPromoCode(code: PromoCode): Promise<"added" | "exists">;
  findPromoCode(code: string): Promise<PromoCode | null>;
  findPromoCodeByDiscount(discountId: string): Promise<PromoCode | null>;
  setPromoCodeActive(code: string, active: boolean): Promise<void>;
  recordPromoPayment(payment: PromoPayment): Promise<void>;
  /** Adds one new account to an active code's count for the day. An unknown or inactive code is ignored. */
  countPromoSignup(code: string, now: Date): Promise<void>;
  adminPromoStats(): Promise<PromoStats[]>;
  adminRecordAction(action: AdminAction): Promise<void>;
  adminListActions(targetUserId: string | null, limit: number): Promise<AdminAction[]>;
  /** Usage before `at` stops counting toward this user's caps (the ledger keeps it). */
  setQuotaReset(userId: string, at: Date): Promise<void>;

  ping(): Promise<void>;
  listDevices(userId: string): Promise<Device[]>;
  revokeDevice(userId: string, deviceId: string, at: Date): Promise<boolean>;
  isDeviceActive(deviceId: string): Promise<boolean>;
  /** Checks the quota and writes the ledger row in one atomic step. Returns a quota code when blocked. */
  reserveUsage(entry: UsageEntry, limits: QuotaLimits, now: Date): Promise<string | null>;
  /** Claim-first dedupe: true only for the first caller of an event id. */
  claimPaddleEvent(eventId: string, type: string, at: Date): Promise<boolean>;
  finishPaddleEvent(eventId: string, at: Date): Promise<void>;
  releasePaddleEvent(eventId: string): Promise<void>;
  recordConsent(consent: Consent): Promise<void>;
  listConsents(userId: string): Promise<Consent[]>;
  putMemoryBlob(blob: MemoryBlob, expectedVersion: number): Promise<PutBlobResult>;
  listMemoryBlobs(userId: string, since: Date | null): Promise<MemoryBlob[]>;
  putDeviceKey(key: MemoryDeviceKey): Promise<void>;
  listDeviceKeys(userId: string): Promise<MemoryDeviceKey[]>;
  exportUser(userId: string): Promise<UserExport | null>;

  findUserByEmail(email: string): Promise<User | null>;
  findUserById(id: string): Promise<User | null>;
  insertUser(user: User): Promise<void>;
  latestLiveCode(email: string, now: Date): Promise<EmailCode | null>;
  insertCode(code: EmailCode): Promise<void>;
  consumeCode(id: string, at: Date): Promise<void>;
  /** Spends one attempt on a code, atomically; false when it has none left, so parallel guesses can't share one. */
  takeCodeAttempt(id: string, maxAttempts: number): Promise<boolean>;
  /** Marks a code used, atomically; false when it already was, so one code opens one session. */
  consumeCodeOnce(id: string, at: Date): Promise<boolean>;
  insertDevice(device: Device): Promise<void>;
  touchDevice(id: string, at: Date): Promise<void>;
  insertSession(session: Session): Promise<void>;
  findSessionByHash(hash: string): Promise<Session | null>;
  revokeSession(id: string, at: Date): Promise<void>;
  /** Revokes a live session, atomically; false when it was already revoked (the refresh token was used before). */
  revokeSessionOnce(id: string, at: Date): Promise<boolean>;
  getSubscription(userId: string): Promise<Subscription | null>;
  upsertSubscription(sub: Subscription): Promise<void>;
  findUserIdByPaddleCustomer(customerId: string): Promise<string | null>;
  usageTotals(userId: string, now: Date): Promise<UsageTotals>;
  insertUsage(entry: UsageEntry): Promise<void>;
  updateUsage(id: string, fields: { promptTokens: number; completionTokens: number; costUsdMicros: number; cachedTokens?: number }): Promise<void>;
  recordModelError(error: ModelError): Promise<void>;
  adminUsageBreakdown(since: Date): Promise<AdminBreakdownRow[]>;
  adminErrorsSince(since: Date): Promise<Array<{ day: string; model: string; status: number; count: number }>>;
  deleteUsage(id: string): Promise<void>;
  hasPaddleEvent(eventId: string): Promise<boolean>;
  recordPaddleEvent(eventId: string, type: string, at: Date): Promise<boolean>;
  findIdentity(provider: IdentityProvider, subject: string): Promise<Identity | null>;
  insertIdentity(identity: Identity): Promise<"inserted" | "exists">;
  setDisplayNameIfEmpty(id: string, name: string): Promise<void>;
  insertWebSession(session: WebSession): Promise<void>;
  findWebSessionByHash(hash: string): Promise<WebSession | null>;
  revokeWebSession(id: string, at: Date): Promise<void>;
  /** Ends every site session of the account that is still open; returns how many (ronda 2, B13). */
  revokeAllWebSessions(userId: string, at: Date): Promise<number>;
  insertOAuthState(state: OAuthState): Promise<void>;
  consumeOAuthState(hash: string, now: Date): Promise<OAuthState | null>;
  insertAppCode(code: AppCode): Promise<void>;
  takeAppCode(hash: string, now: Date): Promise<{ ok: true; code: AppCode } | { ok: false; error: "missing" | "replayed" | "expired" }>;
  takeAuthToken(hash: string, expiresAt: Date, now: Date): Promise<"ok" | "replayed">;
  deleteAccount(userId: string): Promise<void>;
}

export interface UserExport {
  user: User;
  identities: Array<Omit<Identity, "userId">>;
  devices: Device[];
  sessions: Array<Pick<Session, "id" | "deviceId" | "createdAt" | "expiresAt" | "revokedAt">>;
  webSessions: Array<Pick<WebSession, "id" | "createdAt" | "expiresAt" | "revokedAt">>;
  subscription: Subscription | null;
  usage: UsageEntry[];
  consents: Consent[];
  memoryBlobs: MemoryBlob[];
  memoryDeviceKeys: MemoryDeviceKey[];
  /** What the account wrote in the feedback form (ronda 2, B12). */
  feedback: Array<Omit<Feedback, "userId">>;
  /** The problems the account reported in explanations. */
  reports: Array<Omit<ExplanationReport, "userId">>;
  /** The waitlist entry with the account's address, if it signed up before the launch (ronda 2, B12). */
  waitlist: Array<Omit<WaitlistEntry, "id">>;
}
