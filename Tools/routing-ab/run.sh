#!/bin/bash
# A/B of the model routing: A = current, B = cheapFirst (Gemini / Haiku-with-thinking
# first, Sonnet only on a failed check, unreadable JSON or no text in time).
# Same questions (Tools/routing-ab/items.json, 24 items, 19 with answer keys) under
# both, each with its own hard -costCap. The key is read by the app from the Keychain
# (LearnLayer.OpenRouter); nothing secret goes on the command line.
#
#   Tools/routing-ab/run.sh --dry-run      # free: mock answers, no network calls
#   Tools/routing-ab/run.sh                # PAID: caps A $1.10 + B $0.80 = $1.90 max
#   CAP_A=0.6 CAP_B=0.4 Tools/routing-ab/run.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PAPERS="${PAPERS:-/Users/dinissantos/Documents/Projetos/LearnLayer/.eval/papers}"
WORK="${WORK:-/tmp/ll-routing-ab-run}"
CAP_A="${CAP_A:-1.10}"; CAP_B="${CAP_B:-0.80}"
DD="${DD:-/tmp/ll-routing-ab-dd}"
EXTRA=()
if [[ "${1:-}" == "--dry-run" ]]; then EXTRA=(-useMockExplanation); CAP_A=0.0001; CAP_B=0.0001; fi

xcodebuild build -project "$ROOT/LearnLayer.xcodeproj" -scheme LearnLayer -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$DD" -quiet
APP="$DD/Build/Products/Debug/LearnLayer.app/Contents/MacOS/LearnLayer"

for CONFIG in current cheapFirst; do
  DIR="$WORK/$CONFIG"; rm -rf "$DIR"; mkdir -p "$DIR"
  for pdf in $(python3 -c "import json,sys;print(' '.join(sorted({i['pdf'] for i in json.load(open(sys.argv[1]))})))" "$ROOT/Tools/routing-ab/items.json"); do
    ln -s "$PAPERS/$pdf" "$DIR/$pdf"
  done
  cp "$ROOT/Tools/routing-ab/items.json" "$DIR/items.json"
  CAP=$CAP_A; [[ $CONFIG == cheapFirst ]] && CAP=$CAP_B
  echo "== $CONFIG (cap \$$CAP)"
  # Exit 3 = stopped at the cap; the finished items are still reported.
  caffeinate -i "$APP" -evalPapers -solve -noDraw -evalDir "$DIR" -costCap "$CAP" \
    -learnLayerRouting "$CONFIG" -learnLayerPlan "${PLAN:-paid}" ${EXTRA[@]+"${EXTRA[@]}"} | tee "$DIR/run.log" || true
done
python3 "$ROOT/Tools/routing-ab/summary.py" "$WORK" | tee "$WORK/summary.md"
