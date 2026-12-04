#!/usr/bin/env bash
# Builds the Sparkle feed (appcast.xml) for the zips that Tools/release.sh leaves in build/release.
# Signs each update with the EdDSA private key that Sparkle's generate_keys saved in the login
# keychain (Tools/RELEASE.md). Uploading is a separate, manual step: this script prints the commands.
#
# Usage: Tools/make-appcast.sh [download-prefix]
#   download-prefix  where the zips and appcast.xml are served (default https://downloads.getlearnlayer.com/)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PREFIX="${1:-https://downloads.getlearnlayer.com/}"
[[ "$PREFIX" == https://* ]] || { echo "error: the download prefix must be https" >&2; exit 1; }
[[ "$PREFIX" == */ ]] || PREFIX="$PREFIX/"
OUT_DIR="${OUT_DIR:-$ROOT/build/release}"
FEED_DIR="$OUT_DIR/updates"

# Sparkle's tools come with the Swift package; Xcode unpacks them into DerivedData.
TOOL="$(find "$HOME/Library/Developer/Xcode/DerivedData" -path '*artifacts/sparkle/Sparkle/bin/generate_appcast' -type f 2>/dev/null | head -1)"
[[ -x "$TOOL" ]] || { echo "error: generate_appcast not found; build the app once in Xcode so the Sparkle package is fetched" >&2; exit 1; }

shopt -s nullglob
zips=("$OUT_DIR"/LearnLayer-*.zip)
[[ ${#zips[@]} -gt 0 ]] || { echo "error: no LearnLayer-*.zip in $OUT_DIR; run Tools/release.sh first" >&2; exit 1; }

mkdir -p "$FEED_DIR"
cp "${zips[@]}" "$FEED_DIR/"

# Keep the entries of earlier versions: start from the live feed when there is one.
if curl --fail --silent --location --output "$FEED_DIR/appcast.xml.live" "${PREFIX}appcast.xml"; then
  mv "$FEED_DIR/appcast.xml.live" "$FEED_DIR/appcast.xml"
else
  rm -f "$FEED_DIR/appcast.xml.live"
  echo "No live appcast at ${PREFIX}appcast.xml yet; starting a new one."
fi

"$TOOL" --download-url-prefix "$PREFIX" --maximum-versions 3 "$FEED_DIR"

echo
echo "Feed: $FEED_DIR/appcast.xml"
echo "Upload (Cloudflare R2, bucket learnlayer-downloads):"
for zip in "$FEED_DIR"/LearnLayer-*.zip; do
  echo "  npx wrangler r2 object put learnlayer-downloads/$(basename "$zip") --file \"$zip\" --remote"
done
dmg="$(ls -t "$OUT_DIR"/LearnLayer-*.dmg 2>/dev/null | head -1 || true)"
if [[ -n "$dmg" ]]; then
  echo "  npx wrangler r2 object put learnlayer-downloads/LearnLayer.dmg --file \"$dmg\" --content-type application/x-apple-diskimage --remote"
fi
echo "  npx wrangler r2 object put learnlayer-downloads/appcast.xml --file \"$FEED_DIR/appcast.xml\" --content-type application/xml --cache-control 'max-age=300' --remote"
echo "Upload the zips and the DMG before the appcast, so the feed never points at a missing file."
