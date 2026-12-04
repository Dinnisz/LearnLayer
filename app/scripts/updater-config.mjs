// Writes the updater settings that the release merges into the build (`tauri build --config <file>`), from
// UPDATER_PUBKEY (the repository variable LEARNLAYER_UPDATER_PUBKEY: the .pub file made by `tauri signer generate`)
// and UPDATER_ENDPOINT (where installed apps read latest.json). The settings are never committed: a build without them
// has no updater at all (src-tauri/src/updates.rs), which is what CI and local builds want.
//
//   node scripts/updater-config.mjs <out.json>

import { writeFileSync } from "node:fs";

/** The Tauri config fragment that turns the updater on. */
export function updaterConfig(pubkey, endpoint) {
  const key = (pubkey ?? "").trim();
  if (!key) throw new Error("UPDATER_PUBKEY is empty.");
  if (!/^https:\/\//.test(endpoint ?? "")) throw new Error("UPDATER_ENDPOINT must be an https URL.");
  return {
    bundle: { createUpdaterArtifacts: true },
    plugins: {
      updater: {
        pubkey: key,
        endpoints: [endpoint],
        windows: { installMode: "passive" },
      },
    },
  };
}

if (process.argv[1]?.endsWith("updater-config.mjs")) {
  const out = process.argv[2];
  if (!out) {
    console.error("Usage: node scripts/updater-config.mjs <out.json>");
    process.exit(1);
  }
  writeFileSync(out, JSON.stringify(updaterConfig(process.env.UPDATER_PUBKEY, process.env.UPDATER_ENDPOINT), null, 2));
  console.log(`Updater settings written to ${out}`);
}
