// Ronda 2, B4: the public readiness check must not be a way to make the database work on every request.
import { SELF } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { checkReady, resetReadyCache } from "../src/app";

beforeEach(() => resetReadyCache());

describe("readiness check (ronda 2, B4)", () => {
  it("pings the database once for every request in the ten seconds after an answer", async () => {
    let pings = 0;
    const ping = async () => {
      pings += 1;
    };
    const t = 1_000_000;
    const first = checkReady(ping, t);
    expect(first.fresh).toBe(true);
    expect(await first.check).toMatchObject({ ok: true });
    for (const later of [t + 1, t + 5_000, t + 9_999]) {
      const again = checkReady(ping, later);
      expect(again.fresh).toBe(false);
      expect(await again.check).toMatchObject({ ok: true });
    }
    expect(pings).toBe(1);
    const next = checkReady(ping, t + 10_000);
    expect(next.fresh).toBe(true);
    await next.check;
    expect(pings).toBe(2);
  });

  it("shares a failure too, and alerts only once for it", async () => {
    let pings = 0;
    const down = async () => {
      pings += 1;
      throw new Error("no database");
    };
    const first = checkReady(down, 5_000);
    expect(await first.check).toEqual({ ok: false, message: "no database" });
    const second = checkReady(down, 5_500);
    expect(second.fresh).toBe(false);
    expect(await second.check).toEqual({ ok: false, message: "no database" });
    expect(pings).toBe(1);
  });

  it("answers the route from the shared check", async () => {
    const a = await SELF.fetch("https://learnlayer.test/health/ready");
    const b = await SELF.fetch("https://learnlayer.test/health/ready");
    expect(a.status).toBe(200);
    expect(await b.json()).toMatchObject({ ok: true, db: "ok", cached: true });
  });
});
