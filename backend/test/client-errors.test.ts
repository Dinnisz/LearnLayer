import { SELF } from "cloudflare:test";
import { describe, expect, it } from "vitest";
import { scrub } from "../src/clientErrors";

const post = (body: unknown, ip = "203.0.113.7") =>
  SELF.fetch("https://learnlayer.test/v1/client-errors", {
    method: "POST",
    headers: { "content-type": "application/json", "cf-connecting-ip": ip },
    body: JSON.stringify(body),
  });

describe("client error reports", () => {
  it("accepts a report without an account", async () => {
    const response = await post({ message: "TypeError: x is undefined", stack: "at Stage (stage.js:1:2)", version: "0.1.0", platform: "windows", window: "main", kind: "error" });
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ ok: true });
  });

  it("refuses a report with no message", async () => {
    const response = await post({ stack: "at x" }, "203.0.113.8");
    expect(response.status).toBe(400);
  });

  it("limits each address to 30 reports an hour", async () => {
    for (let i = 0; i < 30; i++) expect((await post({ message: `e${i}` }, "203.0.113.9")).status).toBe(200);
    expect((await post({ message: "one too many" }, "203.0.113.9")).status).toBe(429);
  });
});

describe("scrub", () => {
  it("drops emails, URL queries, home paths and long numbers", () => {
    const text = scrub(
      "failed for ana@escola.pt at https://api.getlearnlayer.com/v1/x?token=abc in C:\\Users\\ana\\exame.pdf and /Users/ana/Docs/a.pdf code 1234567",
      300,
    );
    expect(text).not.toContain("ana");
    expect(text).not.toContain("token");
    expect(text).not.toContain("1234567");
    expect(text).toContain("https://api.getlearnlayer.com/v1/x");
  });

  it("cuts to the given length", () => {
    expect(scrub("a".repeat(500), 300)).toHaveLength(300);
  });
});
