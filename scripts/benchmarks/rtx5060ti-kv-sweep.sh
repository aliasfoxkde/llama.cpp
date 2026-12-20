#!/bin/bash
# KV-cache / context-size sweep for the served Qwen3.6-35B-A3B configuration.
#
# usage: rtx5060ti-kv-sweep.sh <model.gguf> <base-port>
#
# The deployed endpoint runs one model with one KV configuration. This sweep
# answers the two questions that decide it: how much speed the KV quant type
# costs at the target context, and how much VRAM a larger aggregate context
# needs. Every row is 8 concurrent clients against one server, because that is
# the shape the endpoint actually serves.

set -u

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

MODEL="${1:?model path required}"
BASE_PORT="${2:?base port required}"

BIN="${LLAMA_SERVER_BIN:-$HOME/Repos/llama-mst/build/bin/llama-server}"
CONC="${CONC_BENCH:-$SCRIPT_DIR/rtx5060ti-concurrency-bench.sh}"
LOG_DIR="${BENCH_LOG_DIR:-$HOME/bench/logs}"
CLIENTS="${BENCH_CLIENTS:-8}"
BENCH_NPRED="${BENCH_NPRED:-512}"

export LLAMA_SERVER_BIN="$BIN"
export BENCH_LOG_DIR
export BENCH_NPRED

mkdir -p "$LOG_DIR"

run_case() {
    local label="$1" per_slot="$2"
    shift 2
    local port=$((BASE_PORT + CASE_INDEX))
    CASE_INDEX=$((CASE_INDEX + 1))

    # Run-to-run spread on this host is ~5%, so a single pass cannot separate
    # a 3% difference from noise. Repeat each case and compare the medians.
    local rep
    for rep in $(seq 1 "${REPS:-1}"); do
        echo "### case $label rep $rep (ctx/slot=$per_slot, port=$port)"
        BENCH_CTX_PER_SLOT="$per_slot" "$CONC" "$label-rep$rep" "$MODEL" "$port" "$CLIENTS" "$@"
    done
}

CASE_INDEX=0

# --- KV quantization at the deployed context size -------------------------
run_case kv-q4_0 8192 -ctk q4_0 -ctv q4_0 -ctkd q4_0 -ctvd q4_0 \
    --spec-type draft-mtp --spec-draft-n-max 1 --spec-draft-ngl 99
run_case kv-q8_0 8192 -ctk q8_0 -ctv q8_0 -ctkd q8_0 -ctvd q8_0 \
    --spec-type draft-mtp --spec-draft-n-max 1 --spec-draft-ngl 99
run_case kv-f16  8192 -ctk f16 -ctv f16 -ctkd f16 -ctvd f16 \
    --spec-type draft-mtp --spec-draft-n-max 1 --spec-draft-ngl 99

# --- aggregate context size at the cheapest KV ----------------------------
run_case ctx-16k  2048 -ctk q4_0 -ctv q4_0 -ctkd q4_0 -ctvd q4_0 \
    --spec-type draft-mtp --spec-draft-n-max 1 --spec-draft-ngl 99
run_case ctx-128k 16384 -ctk q4_0 -ctv q4_0 -ctkd q4_0 -ctvd q4_0 \
    --spec-type draft-mtp --spec-draft-n-max 1 --spec-draft-ngl 99
