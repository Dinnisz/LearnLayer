interface RateBody {
  limit?: number;
  windowMs?: number;
}

interface SpendBody {
  deltaMicros?: number;
  capMicros?: number;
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
    return new Response("not found", { status: 404 });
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
