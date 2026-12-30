import { existsSync, readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { identityFrom, manifest, msixVersion, testIdentity } from "./msix.mjs";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");
const template = read("../packaging/msix/AppxManifest.xml");

describe("the Microsoft Store package", () => {
  it("has a version the Store accepts, in the same order as the app's", () => {
    expect(msixVersion("0.1.4")).toBe("1.1.4.0");
    expect(msixVersion("1.0.0")).toBe("2.0.0.0");
    expect(() => msixVersion("0.2.0-beta")).toThrow();
  });

  it("fills in the whole manifest", () => {
    const text = manifest(template, { ...testIdentity, publisherName: "A & B" }, "0.1.4");
    expect(text).not.toMatch(/@[A-Z_]+@/);
    expect(text).toContain('Version="1.1.4.0"');
    expect(text).toContain("<PublisherDisplayName>A &amp; B</PublisherDisplayName>");
  });

  it("takes Partner Center's identity whole or not at all", () => {
    expect(identityFrom({})).toEqual(testIdentity);
    expect(() => identityFrom({ MSIX_NAME: "x" })).toThrow();
    const env = { MSIX_NAME: "1.LearnLayer", MSIX_PUBLISHER: "CN=1", MSIX_PUBLISHER_NAME: "D" };
    expect(identityFrom(env).displayName).toBe("LearnLayer");
  });

  it("names the same link, startup task and flag as the app", () => {
    const { plugins } = JSON.parse(read("../src-tauri/tauri.conf.json"));
    expect(template).toContain(`<uap3:Protocol Name="${plugins["deep-link"].desktop.schemes[0]}"`);
    const task = /STARTUP_TASK: &str = "([^"]+)"/.exec(read("../src-tauri/src/platform/windows/package.rs"))[1];
    expect(template).toContain(`TaskId="${task}" Enabled="false"`);
    const flag = /AUTOSTART_FLAG: &str = "([^"]+)"/.exec(read("../src-tauri/src/lib.rs"))[1];
    expect(template).toContain(`uap10:Parameters="${flag}"`);
  });

  it("points at icons that exist", () => {
    const icons = [...template.matchAll(/Assets\\([\w.]+)/g)].map((match) => match[1]);
    expect(icons.length).toBeGreaterThan(2);
    for (const icon of icons) {
      expect(existsSync(new URL(`../src-tauri/icons/${icon}`, import.meta.url)), icon).toBe(true);
    }
  });
});
