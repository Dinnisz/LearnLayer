interface RateBody {
  limit?: number;
  windowMs?: number;
}

interface SpendBody {
  deltaMicros?: number;
  capMicros?: number;
}

interface FlagsBody {
  set?: Partial<Pick<RuntimeFlags, "paused">>;
}

export interface RuntimeFlags {
  /** Maintenance mode: every model call answers 503 spend_kill until it is turned off. */
  paused: boolean;
  updatedAt: string | null;
}

interface GateResult {
  ok: boolean;
  retryAfterMs?: number;
  totalMicros?: number;
}

/** One object per user, per IP, and one global object for spend. SQLite-backed. */
export class Gatekeeper {
  constructor(private state: DurableObjectState) {}

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    if (request.method === "POST" && url.pathname === "/reset") {
      await this.state.storage.deleteAll();
      return Response.json({ ok: true });
    }
    if (request.method === "POST" && url.pathname === "/rate") {
      const body = (await request.json()) as RateBody;
      return Response.json(await this.rate(body.limit ?? 30, body.windowMs ?? 60_000));
    }
    if (request.method === "POST" && url.pathname === "/spend") {
      const body = (await request.json()) as SpendBody;
      return Response.json(await this.spend(body.deltaMicros ?? 0, body.capMicros ?? 0));
    }
    if (request.method === "POST" && url.pathname === "/once") {
      // True only the first time a key is seen: alert emails go out once per day / month.
      const body = (await request.json()) as { key?: string };
      const key = `once:${body.key ?? ""}`;
      const seen = await this.state.storage.get<boolean>(key);
      if (!seen) await this.state.storage.put(key, true);
      return Response.json({ first: !seen });
    }
    if (request.method === "POST" && url.pathname === "/flags") {
      const body = (await request.json()) as FlagsBody;
      return Response.json(await this.flags(body));
    }
    return new Response("not found", { status: 404 });
  }

  /** Runtime switches the admin panel flips. A body without `set` only reads them. */
  private async flags(body: FlagsBody): Promise<RuntimeFlags> {
    const current = (await this.state.storage.get<RuntimeFlags>("flags")) ?? { paused: false, updatedAt: null };
    if (!body.set) return current;
    const next: RuntimeFlags = { ...current, ...body.set, updatedAt: new Date().toISOString() };
    await this.state.storage.put("flags", next);
    return next;
  }

  private async rate(limit: number, windowMs: number): Promise<GateResult> {
    const now = Date.now();
    const stored = (await this.state.storage.get<number[]>("hits")) ?? [];
    const hits = stored.filter((stamp) => now - stamp < windowMs);
    if (hits.length >= limit) {
      const oldest = hits[0] ?? now;
      return { ok: false, retryAfterMs: Math.max(0, windowMs - (now - oldest)) };
    }
    hits.push(now);
    await this.state.storage.put("hits", hits.slice(-limit));
    return { ok: true, retryAfterMs: 0 };
  }

  private async spend(deltaMicros: number, capMicros: number): Promise<GateResult> {
    const current = (await this.state.storage.get<number>("total")) ?? 0;
    if (deltaMicros > 0 && capMicros >= 0 && current + deltaMicros > capMicros) {
      return { ok: false, totalMicros: current };
    }
    const next = Math.max(0, current + deltaMicros);
    await this.state.storage.put("total", next);
    return { ok: true, totalMicros: next };
  }
}

export async function postGate(env: { GATE: DurableObjectNamespace }, name: string, path: string, body: unknown): Promise<GateResult> {
  const stub = env.GATE.get(env.GATE.idFromName(name));
  const response = await stub.fetch(`https://gate${path}`, {
    method: "POST",
    body: JSON.stringify(body),
  });
  if (!response.ok) throw new Error(`gate ${path} failed`);
  return response.json() as Promise<GateResult>;
}

export const FLAGS_GATE = "flags";

let cachedFlags: { value: RuntimeFlags; at: number } | null = null;
const FLAGS_TTL_MS = 15_000;

/**
 * Read on every model call, so each isolate keeps the answer for 15 seconds:
 * turning maintenance on reaches every isolate within that time.
 */
export async function readFlags(env: { GATE: DurableObjectNamespace }, fresh = false): Promise<RuntimeFlags> {
  if (!fresh && cachedFlags && Date.now() - cachedFlags.at < FLAGS_TTL_MS) return cachedFlags.value;
  const stub = env.GATE.get(env.GATE.idFromName(FLAGS_GATE));
  const response = await stub.fetch("https://gate/flags", { method: "POST", body: "{}" });
  if (!response.ok) throw new Error("gate /flags failed");
  const value = (await response.json()) as RuntimeFlags;
  cachedFlags = { value, at: Date.now() };
  return value;
}

export async function writeFlags(env: { GATE: DurableObjectNamespace }, set: Partial<Pick<RuntimeFlags, "paused">>): Promise<RuntimeFlags> {
  const stub = env.GATE.get(env.GATE.idFromName(FLAGS_GATE));
  const response = await stub.fetch("https://gate/flags", { method: "POST", body: JSON.stringify({ set }) });
  if (!response.ok) throw new Error("gate /flags failed");
  const value = (await response.json()) as RuntimeFlags;
  cachedFlags = { value, at: Date.now() };
  return value;
}

export function clearFlagsCache(): void {
  cachedFlags = null;
}

/** Claims `key` in the global alerts object. True only for the first caller. */
export async function claimOnce(env: { GATE: DurableObjectNamespace }, key: string): Promise<boolean> {
  const stub = env.GATE.get(env.GATE.idFromName("alerts"));
  const response = await stub.fetch("https://gate/once", { method: "POST", body: JSON.stringify({ key }) });
  if (!response.ok) throw new Error("gate /once failed");
  return ((await response.json()) as { first: boolean }).first;
}
