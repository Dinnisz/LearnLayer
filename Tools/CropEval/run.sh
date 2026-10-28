#!/bin/zsh
# Builds the crop evaluation tool against the app's real crop code: Tools/CropEval/run.sh
set -e
cd "$(dirname "$0")/../.."
swiftc -O -o /tmp/ll-cropeval-bin Tools/CropEval/main.swift LearnLayer/Anywhere/QuestionRegion.swift LearnLayer/Anywhere/QuestionBand.swift 2>&1 | grep -v warning || true
