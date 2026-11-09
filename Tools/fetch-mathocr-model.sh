#!/usr/bin/env bash
# Downloads the Pix2Text formula reader (breezedeus/pix2text-mfr-1.5, ~120 MB) into
# LearnLayer/Resources/MathOCR/. Pinned to one revision and checked by SHA-256; files that are
# already there and correct are skipped. Without them the app reads questions in the cloud.
set -euo pipefail

REPO="breezedeus/pix2text-mfr-1.5"
REVISION="1cef9f0bdcd6a4c63df7de1311fb0894593340cc"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/LearnLayer/Resources/MathOCR"

FILES=(
  "encoder_model.onnx 080a3f660f08bc9ebcacdd96e34be6b6400f8c7e62d7cd0dd8251badc37f610b"
  "decoder_model.onnx 917deb98e91a0453c5f234f58a0f32f9fb037de8527c7eb4ed394daf9e692f2a"
  "tokenizer.json 4ffbeb2143e6a38324bb6111b7a8109530d38a076a8439aa5777535f0a32758a"
)

sha256() {
  shasum -a 256 "$1" | awk '{print $1}'
}

mkdir -p "$DEST"

for entry in "${FILES[@]}"; do
  read -r name expected <<<"$entry"
  target="$DEST/$name"

  if [[ -f "$target" && "$(sha256 "$target")" == "$expected" ]]; then
    echo "ok       $name"
    continue
  fi

  echo "download $name"
  partial="$target.partial"
  rm -f "$partial"
  curl --fail --location --show-error --progress-bar --retry 3 \
    --output "$partial" \
    "https://huggingface.co/$REPO/resolve/$REVISION/$name"

  actual="$(sha256 "$partial")"
  if [[ "$actual" != "$expected" ]]; then
    rm -f "$partial"
    echo "error: $name has SHA-256 $actual, expected $expected" >&2
    exit 1
  fi
  mv "$partial" "$target"
  echo "ok       $name"
done

# The decoder with a KV cache (~4-5x faster per token). Not on Hugging Face: exported from the files above by
# Tools/export-mathocr-past.py. Optional: without it the app reads with decoder_model.onnx.
MERGED="decoder_model_merged.onnx"
MERGED_SHA="77225832edb3176f51b095d021ae39169ceb687fe1cd63e044f278812416374a"
target="$DEST/$MERGED"
if [[ -f "$target" && "$(sha256 "$target")" == "$MERGED_SHA" ]]; then
  echo "ok       $MERGED"
elif [[ -n "${MATHOCR_PAST_URL:-}" ]]; then
  echo "download $MERGED"
  partial="$target.partial"
  rm -f "$partial"
  curl --fail --location --show-error --progress-bar --retry 3 --output "$partial" "$MATHOCR_PAST_URL"
  actual="$(sha256 "$partial")"
  if [[ "$actual" != "$MERGED_SHA" ]]; then
    rm -f "$partial"
    echo "error: $MERGED has SHA-256 $actual, expected $MERGED_SHA" >&2
    exit 1
  fi
  mv "$partial" "$target"
  echo "ok       $MERGED"
else
  if [[ -f "$target" ]]; then
    echo "warning: $MERGED has SHA-256 $(sha256 "$target"), expected $MERGED_SHA" >&2
  fi
  cat <<EOF
missing  $MERGED (optional; the app falls back to decoder_model.onnx). Either set MATHOCR_PAST_URL to a
         copy of it and run this again, or produce it (python deps: torch transformers optimum-onnx onnx onnxruntime):
           # SRC: the pinned files of $REPO@$REVISION, with its config.json and generation_config.json
           python3 Tools/export-mathocr-past.py SRC /tmp/mfr-export
           python3 Tools/verify-mathocr-past.py SRC /tmp/mfr-export/past/$MERGED
           cp /tmp/mfr-export/past/$MERGED "$DEST/" && shasum -a 256 "$DEST/$MERGED"   # expect $MERGED_SHA
EOF
fi

echo "Formula reader ready in $DEST"
