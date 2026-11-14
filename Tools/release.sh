#!/usr/bin/env bash
# Builds the LearnLayer release for direct download (outside the Mac App Store):
#   1. archive in Release with the Hardened Runtime and a secure timestamp
#   2. export signed with the Developer ID Application certificate
#   3. notarize the app and staple the ticket
#   4. wrap it in a DMG (app + Applications link), sign, notarize and staple the DMG
#   5. keep a zip of the stapled app for Sparkle updates, and print size and SHA-256
#
# One-time setup (see Tools/RELEASE.md): a Developer ID Application certificate in the
# login keychain, and a notarytool profile saved with
#   xcrun notarytool store-credentials learnlayer-notary --apple-id <id> --team-id WAQNK4TSVG
# No password or key is ever read from this file or from the repository.
#
# Usage: Tools/release.sh [--no-notarize] [--allow-dirty]
#   --no-notarize  sign and build the DMG, skip Apple's notary service (a local check only:
#                  Gatekeeper will block this DMG on other Macs)
#   --allow-dirty  build even with uncommitted changes
# Environment: TEAM_ID (default WAQNK4TSVG), NOTARY_PROFILE (default learnlayer-notary),
#              OUT_DIR (default build/release)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

TEAM_ID="${TEAM_ID:-WAQNK4TSVG}"
NOTARY_PROFILE="${NOTARY_PROFILE:-learnlayer-notary}"
OUT_DIR="${OUT_DIR:-$ROOT/build/release}"
SCHEME="LearnLayer"
APP_NAME="LearnLayer"
NOTARIZE=1
ALLOW_DIRTY=0

for arg in "$@"; do
  case "$arg" in
    --no-notarize) NOTARIZE=0 ;;
    --allow-dirty) ALLOW_DIRTY=1 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

step() { printf '\n==> %s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

# --- Preflight -------------------------------------------------------------------------------

[[ "$(uname -s)" == "Darwin" ]] || fail "run this on a Mac"
command -v xcodebuild >/dev/null || fail "xcodebuild not found (install Xcode)"

if [[ $ALLOW_DIRTY -eq 0 ]] && [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  fail "uncommitted changes; commit them or pass --allow-dirty"
fi

IDENTITY="$(security find-identity -v -p codesigning | grep "Developer ID Application" | grep "($TEAM_ID)" | head -1 | sed -E 's/.*"(.*)"/\1/' || true)"
[[ -n "$IDENTITY" ]] || fail "no 'Developer ID Application' certificate for team $TEAM_ID in the keychain (Tools/RELEASE.md, step 2)"
echo "Signing identity: $IDENTITY"

if [[ $NOTARIZE -eq 1 ]]; then
  xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
    || fail "notarytool profile '$NOTARY_PROFILE' not found or not valid (Tools/RELEASE.md, step 3)"
fi

if ! ls LearnLayer/Resources/MathOCR/*.onnx >/dev/null 2>&1; then
  echo "warning: the formula model is missing (Tools/fetch-mathocr-model.sh); this build reads formulas in the cloud"
fi

ARCHIVE="$OUT_DIR/$APP_NAME.xcarchive"
EXPORT_DIR="$OUT_DIR/export"
rm -rf "$ARCHIVE" "$EXPORT_DIR"
mkdir -p "$OUT_DIR"

# --- 1. Archive --------------------------------------------------------------------------------

step "Archive (Release, Hardened Runtime)"
xcodebuild archive \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  ENABLE_HARDENED_RUNTIME=YES \
  OTHER_CODE_SIGN_FLAGS="--timestamp" \
  | grep -E "error:|warning: .*sign|ARCHIVE (SUCCEEDED|FAILED)" || true
[[ -d "$ARCHIVE" ]] || fail "archive failed; run the xcodebuild command above without the filter to see why"

# --- 2. Export with Developer ID ----------------------------------------------------------------

step "Export (Developer ID)"
EXPORT_OPTIONS="$OUT_DIR/ExportOptions.plist"
cat > "$EXPORT_OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>destination</key><string>export</string>
</dict>
</plist>
PLIST
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_OPTIONS" \
  -allowProvisioningUpdates \
  | grep -E "error:|EXPORT (SUCCEEDED|FAILED)" || true

APP="$EXPORT_DIR/$APP_NAME.app"
[[ -d "$APP" ]] || fail "export failed"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")"
echo "Version $VERSION ($BUILD)"

step "Check the signature"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign -dv "$APP" 2>&1 | grep -q "flags=.*runtime" || fail "the Hardened Runtime is not on; Apple will refuse to notarize"
codesign -dv "$APP" 2>&1 | grep -q "Authority=Developer ID Application" || fail "not signed with Developer ID"
codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q "get-task-allow" \
  && fail "the app has the debug entitlement get-task-allow; Apple will refuse to notarize"

notarize() { # $1 file to submit
  local log="$OUT_DIR/notary-$(basename "$1").json"
  echo "Submitting $(basename "$1") to the notary service (this takes a few minutes)…"
  if ! xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$log"; then
    cat "$log" >&2
    fail "notarization failed to run"
  fi
  local status id
  status="$(/usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status",""))' "$log")"
  id="$(/usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("id",""))' "$log")"
  if [[ "$status" != "Accepted" ]]; then
    xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" >&2 || true
    fail "Apple did not accept $(basename "$1") (status: $status)"
  fi
  echo "Accepted ($id)"
}

ZIP="$OUT_DIR/$APP_NAME-$VERSION.zip"
DMG="$OUT_DIR/$APP_NAME-$VERSION.dmg"
rm -f "$ZIP" "$DMG"

# --- 3. Notarize and staple the app ------------------------------------------------------------

if [[ $NOTARIZE -eq 1 ]]; then
  step "Notarize the app"
  ditto -c -k --keepParent "$APP" "$OUT_DIR/notary-upload.zip"
  notarize "$OUT_DIR/notary-upload.zip"
  rm -f "$OUT_DIR/notary-upload.zip"
  xcrun stapler staple "$APP"
fi

# The zip Sparkle downloads: the stapled app, so an update opens without a network check.
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

# --- 4. DMG ------------------------------------------------------------------------------------

step "Build the DMG"
STAGING="$OUT_DIR/dmg"
rm -rf "$STAGING"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGING"
codesign --sign "$IDENTITY" --timestamp "$DMG"

if [[ $NOTARIZE -eq 1 ]]; then
  step "Notarize the DMG"
  notarize "$DMG"
  xcrun stapler staple "$DMG"

  step "Gatekeeper check"
  spctl --assess --type exec --verbose=2 "$APP"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi

# --- 5. Summary --------------------------------------------------------------------------------

step "Done"
for file in "$DMG" "$ZIP"; do
  printf '%s\n  %s bytes\n  sha256 %s\n' "$file" "$(stat -f %z "$file")" "$(shasum -a 256 "$file" | awk '{print $1}')"
done
if [[ $NOTARIZE -eq 0 ]]; then
  echo "Not notarized (--no-notarize): Gatekeeper blocks this DMG on other Macs."
fi
