// Ronda 2, B6: crate versions with a known advisory must not come back into the app's lock file.
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const lock = readFileSync(new URL("../src-tauri/Cargo.lock", import.meta.url), "utf8").replace(/\r\n/g, "\n");

/** Every locked version of a crate. */
function versions(name) {
  return [...lock.matchAll(/\[\[package\]\]\nname = "([^"]+)"\nversion = "([^"]+)"/g)]
    .filter((match) => match[1] === name)
    .map((match) => match[2]);
}

function atLeast(version, minimum) {
  const a = version.split(/[.+-]/).map(Number);
  const b = minimum.split(".").map(Number);
  for (let i = 0; i < b.length; i++) {
    if ((a[i] ?? 0) !== b[i]) return (a[i] ?? 0) > b[i];
  }
  return true;
}

// The first fixed version of each crate, from `cargo audit` (RustSec).
const fixed = [
  ["url", "2.5.9"], // RUSTSEC-2026-0592: Url::origin() overflows the stack on nested blob: URLs
  ["cookie", "0.18.3"], // RUSTSEC-2026-0594
  ["pin-project-lite", "0.2.18"], // 0.2.17 was yanked
];

describe("Cargo.lock", () => {
  it.each(fixed)("locks %s at %s or later", (name, minimum) => {
    const locked = versions(name);
    expect(locked.length, name).toBeGreaterThan(0);
    for (const version of locked) expect(atLeast(version, minimum), `${name} ${version}`).toBe(true);
  });
});
