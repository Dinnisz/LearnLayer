import { describe, expect, it } from "vitest";
import { buildManifest } from "./latest-json.mjs";
import { updaterConfig } from "./updater-config.mjs";

const base = "https://github.com/Dinnisz/learnlayer-windows/releases/download/v0.2.0";
const now = new Date("2026-12-04T20:00:00.123Z");

describe("latest.json", () => {
  it("lists each signed package with its release URL", () => {
    const manifest = buildManifest({
      version: "0.2.0",
      base,
      signatures: { "windows-x86_64": "sig-win\n", "darwin-aarch64": "sig-mac" },
      now,
    });
    expect(manifest).toEqual({
      version: "0.2.0",
      notes: "LearnLayer 0.2.0",
      pub_date: "2026-12-04T20:00:00Z",
      platforms: {
        "windows-x86_64": { signature: "sig-win", url: `${base}/LearnLayer-Windows-Setup.exe` },
        "darwin-aarch64": { signature: "sig-mac", url: `${base}/LearnLayer-Mac.app.tar.gz` },
      },
    });
  });

  it("keeps the other system from an earlier run of the same version", () => {
    const previous = buildManifest({ version: "0.2.0", base, signatures: { "darwin-aarch64": "sig-mac" }, now });
    const manifest = buildManifest({
      version: "0.2.0",
      base,
      signatures: { "windows-x86_64": "sig-win" },
      previous,
      now,
    });
    expect(Object.keys(manifest.platforms).sort()).toEqual(["darwin-aarch64", "windows-x86_64"]);
  });

  it("drops an older version's entries", () => {
    const previous = buildManifest({ version: "0.1.0", base, signatures: { "darwin-aarch64": "old" }, now });
    const manifest = buildManifest({
      version: "0.2.0",
      base,
      signatures: { "windows-x86_64": "sig-win" },
      previous,
      now,
    });
    expect(Object.keys(manifest.platforms)).toEqual(["windows-x86_64"]);
  });

  it("is not written without a signed package", () => {
    expect(buildManifest({ version: "0.2.0", base, signatures: {}, now })).toBeNull();
    expect(buildManifest({ version: "0.2.0", base, signatures: { "windows-x86_64": "  " }, now })).toBeNull();
  });
});

describe("updater settings", () => {
  it("turns on the updater artifacts and the endpoint", () => {
    const config = updaterConfig(" PUBKEY \n", "https://github.com/x/y/releases/latest/download/latest.json");
    expect(config.bundle.createUpdaterArtifacts).toBe(true);
    expect(config.plugins.updater.pubkey).toBe("PUBKEY");
    expect(config.plugins.updater.endpoints).toEqual(["https://github.com/x/y/releases/latest/download/latest.json"]);
  });

  it("refuses an empty key or a plain-http endpoint", () => {
    expect(() => updaterConfig("", "https://x")).toThrow();
    expect(() => updaterConfig("KEY", "http://x")).toThrow();
  });
});
