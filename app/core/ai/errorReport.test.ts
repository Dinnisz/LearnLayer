import { describe, expect, it } from "vitest";
import { cleanStack, cleanText, describeError, maxReportsPerWindow, ReportBudget } from "./errorReport";

describe("error reports", () => {
  it("keeps the error's name and message", () => {
    expect(describeError(new TypeError("x is undefined"))?.message).toBe("TypeError: x is undefined");
    expect(describeError("plain text")?.message).toBe("plain text");
  });

  it("removes emails, folders, URL queries and long numbers", () => {
    const text = cleanText(
      "ana@escola.pt opened C:\\Users\\ana\\exame.pdf and /Users/ana/x.pdf via https://api.getlearnlayer.com/v1/a?t=1 #1234567",
    );
    expect(text).not.toMatch(/ana|t=1|1234567/);
    expect(text).toContain("https://api.getlearnlayer.com/v1/a");
  });

  it("cuts stack locations to file names", () => {
    const error = new Error("boom");
    error.stack = [
      "Error: boom",
      "    at render (tauri://localhost/assets/Stage-ab12.js:10:5)",
      "    at http://ipc.localhost/assets/index-9f.js:3:7",
    ].join("\n");
    expect(cleanStack(error.stack)).toBe("at render (Stage-ab12.js:10:5)\nat index-9f.js:3:7");
  });

  it("ignores cancelled requests and browser notices", () => {
    expect(describeError(new DOMException("The operation was aborted.", "AbortError"))).toBeNull();
    expect(describeError("ResizeObserver loop completed with undelivered notifications.")).toBeNull();
    expect(describeError("")).toBeNull();
  });

  it("sends each message once and only a few per window", () => {
    const budget = new ReportBudget();
    expect(budget.take("a")).toBe(true);
    expect(budget.take("a")).toBe(false);
    for (let i = 1; i < maxReportsPerWindow; i++) expect(budget.take(`m${i}`)).toBe(true);
    expect(budget.take("one more")).toBe(false);
  });
});
