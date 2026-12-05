#!/usr/bin/env bash
# Turns on automatic updates for the releases, once (docs/LANCAMENTO.md, step 2). Run it yourself on your Mac:
#
#   bash scripts/setup-updater-keys.sh
#
# 1. Makes the update signing key pair with Tauri (it asks for a password: choose one and keep it).
# 2. Puts the private key and its password in the repository's secrets, and the public key in its variables, with the
#    GitHub CLI (`gh auth login` first if it isn't signed in).
#
# Keep ~/.tauri/learnlayer-updates.key and the password somewhere safe (a password manager): without them no update
# can ever reach the people who already installed the app. Never commit them.

set -euo pipefail

repo="Dinnisz/learnlayer-windows"
key="$HOME/.tauri/learnlayer-updates.key"
cd "$(dirname "$0")/.."

if [[ -f "$key" ]]; then
  echo "A key already exists at $key: it is used as it is (delete it first only if you mean to start over)."
else
  mkdir -p "$(dirname "$key")"
  npx tauri signer generate -w "$key"
fi

read -r -s -p "The key's password (the one you just chose): " password
echo

gh secret set TAURI_SIGNING_PRIVATE_KEY --repo "$repo" < "$key"
printf '%s' "$password" | gh secret set TAURI_SIGNING_PRIVATE_KEY_PASSWORD --repo "$repo"
gh variable set LEARNLAYER_UPDATER_PUBKEY --repo "$repo" < "$key.pub"

echo "Done. The next release (a new version tag) carries signed updates and latest.json."
echo "Keep $key and its password safe."
