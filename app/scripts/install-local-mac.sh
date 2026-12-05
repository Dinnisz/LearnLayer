#!/bin/zsh
# Builds the Mac app (Debug) and installs it as ~/Applications/LearnLayer Desktop.app for testing on this Mac,
# beside the Swift app (another folder, other Keychain items, another identifier). M2 of the Mac report.
#
#   scripts/install-local-mac.sh            build, sign, install and open
#   scripts/install-local-mac.sh --no-build install the last build
#
# Signing always with the same identity keeps Accessibility, Screen Recording and the microphone: macOS ties them to
# the signature. The identity is a local one (Keychain Access › Certificate Assistant › Create a Certificate, code
# signing); set LEARNLAYER_SIGNING to use another. The app talks to the test server unless config.json says otherwise.
set -euo pipefail

root="${0:A:h:h}"
identity="${LEARNLAYER_SIGNING:-LearnLayer Local Signing}"
identifier="si.learnlayer.LearnLayer.Desktop"
built="$root/src-tauri/target/debug/bundle/macos/LearnLayer.app"
installed="$HOME/Applications/LearnLayer Desktop.app"
data="$HOME/Library/Application Support/LearnLayer Desktop"
test_server="https://learnlayer-api-test.dinnisz.workers.dev"

if [[ "${1:-}" != "--no-build" ]]; then
  export PATH="$HOME/.cargo/bin:$PATH"
  (cd "$root" && npx tauri build --debug --bundles app)
fi
[[ -d "$built" ]] || { echo "No build at $built" >&2; exit 1; }

# The running copy first, so the new one is the only ⌥-click tap.
osascript -e 'quit app "LearnLayer Desktop"' 2>/dev/null || true
sleep 1
pkill -f "LearnLayer Desktop.app/Contents/MacOS" 2>/dev/null || true

mkdir -p "$HOME/Applications"
rm -rf "$installed"
ditto "$built" "$installed"
codesign --force --deep --sign "$identity" --identifier "$identifier" \
  --entitlements "$root/src-tauri/Entitlements.plist" "$installed"
codesign --verify --deep --strict "$installed"

# The test server until the production site exists (src-tauri/src/config.rs reads this file).
mkdir -p "$data"
if [[ ! -f "$data/config.json" ]]; then
  printf '{"LEARNLAYER_API_BASE": "%s", "LEARNLAYER_SITE_BASE": "%s"}\n' "$test_server" "$test_server" > "$data/config.json"
fi

# The English voice (src-tauri/src/kokoro.rs): a Kokoro install, when this Mac has one, named in config.json once.
kokoro="${LEARNLAYER_KOKORO_ROOT:-$HOME/Documents/Projetos/nexo-voice-experiments/kokoro-en-compare}"
if [[ -x "$kokoro/.venv/bin/python" && -f "$kokoro/models/kokoro-v1.0.onnx" ]]; then
  node -e '
    const fs = require("fs"), [file, root] = process.argv.slice(1);
    const config = JSON.parse(fs.readFileSync(file, "utf8"));
    if (!config.LEARNLAYER_KOKORO_ROOT) {
      config.LEARNLAYER_KOKORO_ROOT = root;
      fs.writeFileSync(file, JSON.stringify(config) + "\n");
    }' "$data/config.json" "$kokoro"
fi

# Both apps would answer every ⌥-click.
osascript -e 'quit app "LearnLayer"' 2>/dev/null || true
open "$installed"
echo "Installed $installed"
