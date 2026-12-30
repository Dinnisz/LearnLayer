// Packs the built Windows app as an MSIX for the Microsoft Store, which signs it. Run it on Windows after
// `npx tauri build --no-bundle`, without the updater's settings: the Store updates the app itself.
//
//   node scripts/msix.mjs <out folder>
//
// The identity comes from Partner Center (Product identity), in MSIX_NAME, MSIX_PUBLISHER, MSIX_PUBLISHER_NAME and,
// if the reserved name isn't LearnLayer, MSIX_DISPLAY_NAME. Without them the package is only good for testing.

import { execFileSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(fileURLToPath(new URL("..", import.meta.url)));
const assets = ["StoreLogo.png", "Square44x44Logo.png", "Square150x150Logo.png"];

export const testIdentity = {
  name: "LearnLayer.Test",
  publisher: "CN=LearnLayer Test",
  publisherName: "LearnLayer Test",
  displayName: "LearnLayer",
};

/** The Store refuses a version that starts with 0 and keeps the fourth number, so 0.1.4 becomes 1.1.4.0. */
export function msixVersion(version) {
  const match = /^(\d+)\.(\d+)\.(\d+)$/.exec(version);
  if (!match) throw new Error(`Not a plain x.y.z version: ${version}`);
  return `${Number(match[1]) + 1}.${match[2]}.${match[3]}.0`;
}

const escapeXml = (text) =>
  text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

export function manifest(template, identity, version) {
  const values = {
    NAME: identity.name,
    PUBLISHER: identity.publisher,
    PUBLISHER_NAME: identity.publisherName,
    DISPLAY_NAME: identity.displayName,
    VERSION: msixVersion(version),
  };
  return template.replace(/@([A-Z_]+)@/g, (_, key) => {
    if (!values[key]) throw new Error(`No value for ${key}`);
    return escapeXml(values[key]);
  });
}

/** Partner Center's identity, all three values or none. */
export function identityFrom(env) {
  const given = [env.MSIX_NAME, env.MSIX_PUBLISHER, env.MSIX_PUBLISHER_NAME];
  if (given.every((value) => !value)) return testIdentity;
  if (given.some((value) => !value)) throw new Error("Set MSIX_NAME, MSIX_PUBLISHER and MSIX_PUBLISHER_NAME together.");
  const [name, publisher, publisherName] = given;
  return { name, publisher, publisherName, displayName: env.MSIX_DISPLAY_NAME || "LearnLayer" };
}

/** makeappx.exe of the newest Windows SDK here. */
function makeappx() {
  const kits = "C:\\Program Files (x86)\\Windows Kits\\10\\bin";
  const found = readdirSync(kits)
    .filter((name) => /^10\./.test(name))
    .sort((a, b) => a.localeCompare(b, "en", { numeric: true }))
    .map((name) => join(kits, name, "x64", "makeappx.exe"))
    .filter(existsSync);
  if (!found.length) throw new Error("makeappx.exe not found: install the Windows SDK.");
  return found[found.length - 1];
}

function pack(out) {
  const { version } = JSON.parse(readFileSync(join(root, "src-tauri", "tauri.conf.json"), "utf8"));
  const template = readFileSync(join(root, "packaging", "msix", "AppxManifest.xml"), "utf8");
  const layout = join(out, "layout");
  rmSync(layout, { recursive: true, force: true });
  mkdirSync(join(layout, "Assets"), { recursive: true });
  writeFileSync(join(layout, "AppxManifest.xml"), manifest(template, identityFrom(process.env), version));
  copyFileSync(join(root, "src-tauri", "target", "release", "learnlayer.exe"), join(layout, "LearnLayer.exe"));
  for (const name of assets) copyFileSync(join(root, "src-tauri", "icons", name), join(layout, "Assets", name));
  const file = join(out, "LearnLayer.msix");
  execFileSync(makeappx(), ["pack", "/o", "/d", layout, "/p", file], { stdio: "inherit" });
  console.log(`Wrote ${file}`);
}

if (process.argv[1]?.endsWith("msix.mjs")) {
  if (!process.argv[2]) {
    console.error("Usage: node scripts/msix.mjs <out folder>");
    process.exit(1);
  }
  pack(resolve(process.argv[2]));
}
