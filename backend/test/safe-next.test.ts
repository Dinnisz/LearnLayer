// Ronda 2, N1: where the site goes after signing in must stay on the site. The site (landing) and the server
// (backend) each keep a copy of the rule; both are checked here with the same cases.
import { describe, expect, it } from "vitest";
import { safeNext, safeNextPath } from "../src/accounts";
import { safeNextPath as siteSafeNextPath } from "../../landing/src/scripts/next-path";

const leaving = [
  "/\\evil.example",
  "/\t/evil.example",
  "/\n/evil.example",
  "/\r/evil.example",
  "/\u0000/evil.example",
  "//evil.example",
  "///evil.example",
  "https://evil.example",
  "javascript:alert(1)",
  "evil.example",
  "",
  `/${"a".repeat(200)}`,
];
const staying = ["/account", "/admin?days=30#costs", "/en/account", "/%2F%2Fevil.example", "/checkout?interval=year&plan=pro"];

describe.each([
  ["server", safeNextPath],
  ["site", siteSafeNextPath],
])("safeNextPath (%s)", (_where, rule) => {
  it.each(leaving)("refuses %j", (value) => {
    expect(rule(value)).toBeNull();
  });

  it.each(staying)("keeps %j", (value) => {
    expect(rule(value)).toBe(value);
  });

  it("refuses what is not a string", () => {
    expect(rule(null)).toBeNull();
    expect(rule(undefined)).toBeNull();
    expect(rule(["/account"])).toBeNull();
  });
});

describe("safeNext", () => {
  it("falls back to the account page", () => {
    expect(safeNext("/\t/evil.example")).toBe("/account");
    expect(safeNext("/admin")).toBe("/admin");
  });
});
