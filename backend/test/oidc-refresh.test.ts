// Ronda 2, B14: a made-up key id must not make the server fetch Google's or Apple's keys on every login attempt.
import { fetchMock } from "cloudflare:test";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { clearOidcCache, verifyOidcToken } from "../src/oidc";

const jwksUrl = "https://jwks.example/keys";
let fetches = 0;

function tokenWithKid(kid: string): string {
  const encode = (value: unknown) => btoa(JSON.stringify(value)).replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_");
  return `${encode({ alg: "RS256", kid })}.${encode({ sub: "x", exp: 9_999_999_999 })}.${"A".repeat(40)}`;
}

beforeAll(() => {
  fetchMock.activate();
  fetchMock.disableNetConnect();
  fetchMock
    .get("https://jwks.example")
    .intercept({ path: "/keys" })
    .reply(200, () => {
      fetches++;
      return JSON.stringify({ keys: [{ kid: "real", kty: "RSA", n: "AQAB", e: "AQAB", alg: "RS256" }] });
    }, { headers: { "content-type": "application/json" } })
    .persist();
});

afterAll(() => fetchMock.deactivate());

beforeEach(() => {
  clearOidcCache();
  fetches = 0;
});

describe("JWKS refresh on an unknown key id (ronda 2, B14)", () => {
  it("fetches the keys at most twice for many made-up key ids in a minute", async () => {
    const options = { jwksUrl, issuers: ["https://issuer.example"], audiences: ["aud"] };
    for (let i = 0; i < 10; i++) {
      expect(await verifyOidcToken(tokenWithKid(`made-up-${i}`), options)).toEqual({ ok: false, error: "bad_token" });
    }
    // Once to fill the cache, once forced for the first unknown kid; the other nine wait for the minute to pass.
    expect(fetches).toBe(2);
  });

  it("still refreshes for an unknown key id once the throttle is reset", async () => {
    const options = { jwksUrl, issuers: ["https://issuer.example"], audiences: ["aud"] };
    await verifyOidcToken(tokenWithKid("first"), options);
    expect(fetches).toBe(2);
    clearOidcCache();
    await verifyOidcToken(tokenWithKid("second"), options);
    expect(fetches).toBe(4);
  });
});
