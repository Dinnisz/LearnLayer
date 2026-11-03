#!/bin/zsh
# Runs every option over a crops folder and scores it:  Tools/LocalOCR/run_all.sh <crops dir> <work dir>
# Needs: /tmp/lo/m (venv with torch/optimum/onnxruntime), /tmp/lo/models (pix2text-mfd/mfr), Tools/LocalOCR/build.sh run first.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"; CROPS=$1; WORK=$2; mkdir -p $WORK
cd $CROPS; FILES=($(ls | grep -E '\.(png|jpg)$' | sed "s#^#$CROPS/#"))
BIN=/tmp/ll-localocr-bin
$BIN figures $WORK/figs.json $FILES; $BIN lines $WORK/lines.json $FILES
FIGURES_JSON=$WORK/figs.json LINES_JSON=$WORK/lines.json /tmp/lo/m/bin/python $HERE/hybrid.py $WORK/formulas.json $WORK/timings.json $FILES 2>&1 | grep -v -i -e warn -e NOTE -e "Could not find" -e "slow image"
$BIN naive $WORK/res_naive.json $FILES; $BIN rules $WORK/res_rules.json $FILES; $BIN hybrid $WORK/res_hybrid.json --formulas $WORK/formulas.json $FILES
for r in naive rules hybrid; do echo "== $r"; /tmp/lo/v/bin/python $HERE/score.py $WORK/res_$r.json | grep -E "TUNING|HELD|TOTAL"; done
