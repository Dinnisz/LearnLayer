#!/bin/zsh
# Builds the local-OCR evaluation tool against the app's real sources: Tools/LocalOCR/build.sh
set -e
cd "$(dirname "$0")/../.."
swiftc -O -o /tmp/ll-localocr-bin Tools/LocalOCR/main.swift \
  LearnLayer/Problems/LocalTranscriber.swift LearnLayer/Problems/LocalTranscriptionRepair.swift LearnLayer/Problems/LocalTranscriberSpelling.swift \
  LearnLayer/Problems/QuestionTranscription.swift LearnLayer/Anywhere/QuestionRegion.swift LearnLayer/Anywhere/QuestionBand.swift 2>&1 | grep -E "error" -A3 || true
