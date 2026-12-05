// Ronda 2, M6: the server decides which OpenRouter providers may see a student's question.
import { describe, expect, it } from "vitest";
import { providerPreferences } from "../src/proxy";

describe("providerPreferences", () => {
  it("always denies data collection unless the server allows it", () => {
    expect(providerPreferences(undefined, {})).toEqual({ data_collection: "deny" });
    expect(providerPreferences({ data_collection: "allow" }, {})).toEqual({ data_collection: "deny" });
    expect(providerPreferences(undefined, { OPENROUTER_DATA_COLLECTION: " Allow " })).toBeNull();
    expect(providerPreferences(undefined, { OPENROUTER_DATA_COLLECTION: "deny" })).toEqual({ data_collection: "deny" });
  });

  it("keeps only the sort order and the fallback switch from the client", () => {
    expect(providerPreferences({ sort: "latency", allow_fallbacks: true, only: ["X"], order: ["Y"], ignore: ["Z"], zdr: false }, {})).toEqual({
      sort: "latency",
      allow_fallbacks: true,
      data_collection: "deny",
    });
    expect(providerPreferences({ sort: "cheapest-of-all", allow_fallbacks: "yes" }, {})).toEqual({ data_collection: "deny" });
    expect(providerPreferences(["latency"], {})).toEqual({ data_collection: "deny" });
  });
});
