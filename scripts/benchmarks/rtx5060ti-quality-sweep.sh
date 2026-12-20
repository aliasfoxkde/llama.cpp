#!/bin/bash
# Run the quality probe over every quantization of the target model.
#
# usage: rtx5060ti-quality-sweep.sh <output.jsonl> <model.gguf> ...
#
# Each model is probed with the same task list at temperature 0, so the
# scores are comparable. The output is JSON Lines: one object per model.

set -u

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

OUT="${1:?output path required}"
shift

QUALITY="${QUALITY_BENCH:-$SCRIPT_DIR/rtx5060ti-quality-bench.sh}"

for model in "$@"; do
    label=$(basename "$model" .gguf)
    "$QUALITY" "$label" "$model" 8140 2>/dev/null | tee -a "$OUT"
done
