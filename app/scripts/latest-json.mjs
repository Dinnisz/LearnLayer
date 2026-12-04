// Writes latest.json, the manifest that installed apps read to find an update (Tauri's updater, static JSON form).
// It lists each system whose signed update package this release run built, and keeps the other system's entry from
// the release's previous latest.json when that one is for the same version, so a run that built only Windows doesn't
// take the Mac's update away. With no signed package at all, nothing is written.
//
//   node scripts/latest-json.mjs <out dir> <download base> <version> <previous latest.json> <new latest.json>

import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

/** The update packages the release publishes, by Tauri's platform key. The Windows update is the installer itself. */
export const PACKAGES = {
  "windows-x86_64": "LearnLayer-Windows-Setup.exe",
  "darwin-aarch64": "LearnLayer-Mac.app.tar.gz",
};

/**
 * The manifest, or null when there is nothing to update to.
 * `signatures` maps a platform key to the contents of its .sig file; `previous` is the release's earlier manifest.
 */
export function buildManifest({ version, base, signatures, previous = null, now = new Date() }) {
  const platforms = {};
  if (previous && previous.version === version && previous.platforms && typeof previous.platforms === "object") {
    for (const [key, entry] of Object.entries(previous.platforms)) {
      if (key in PACKAGES && entry?.signature && entry?.url) platforms[key] = entry;
    }
  }
  for (const [key, signature] of Object.entries(signatures)) {
    const trimmed = (signature ?? "").trim();
    if (!(key in PACKAGES) || !trimmed) continue;
    platforms[key] = { signature: trimmed, url: `${base.replace(/\/$/, "")}/${PACKAGES[key]}` };
  }
  if (Object.keys(platforms).length === 0) return null;
  return { version, notes: `LearnLayer ${version}`, pub_date: now.toISOString().replace(/\.\d{3}Z$/, "Z"), platforms };
}

function readJson(path) {
  try {
    return existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null;
  } catch {
    return null;
  }
}

if (process.argv[1]?.endsWith("latest-json.mjs")) {
  const [outDir, base, version, previousPath, target] = process.argv.slice(2);
  if (!outDir || !base || !version || !target) {
    console.error(
      "Usage: node scripts/latest-json.mjs <out dir> <download base> <version> <previous latest.json> <new latest.json>",
    );
    process.exit(1);
  }
  const signatures = {};
  for (const [key, file] of Object.entries(PACKAGES)) {
    const sig = join(outDir, `${file}.sig`);
    if (existsSync(sig)) signatures[key] = readFileSync(sig, "utf8");
  }
  const manifest = buildManifest({ version, base, signatures, previous: previousPath ? readJson(previousPath) : null });
  if (!manifest) {
    console.log("No signed update package: latest.json not written (automatic updates are off).");
  } else {
    writeFileSync(target, JSON.stringify(manifest, null, 2));
    console.log(`latest.json for ${version}: ${Object.keys(manifest.platforms).join(", ")}`);
  }
}
