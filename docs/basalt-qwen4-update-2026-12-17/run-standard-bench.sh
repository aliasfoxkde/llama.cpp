#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 6 ]; then
    echo "usage: $0 LABEL MODEL KV DRAFTER SPEC MAX_RUNNING" >&2
    exit 2
fi

LABEL="$1"
MODEL="$2"
KV="$3"
DRAFTER="$4"
SPEC="$5"
MAX_RUNNING="$6"
ENGINE_DIR="${ENGINE_DIR:-$HOME/basalt-qwen4-next/releases/0.8.0/basalt-v0.8.0-linux-x64}"
OUT="${OUT:-$HOME/basalt-qwen4-next/results}"
REPETITIONS="${REPETITIONS:-3}"
MAX_CONTEXT="${MAX_CONTEXT:-131072}"
mkdir -p "$OUT"
LOG="$OUT/${LABEL}-standard-bench.txt"
BENCH="$ENGINE_DIR/bin/basalt-bench"

{
    echo "time=$(date -Is)"
    echo "engine=$ENGINE_DIR"
    "$ENGINE_DIR/bin/basalt" --version
    echo "model=$MODEL"
    if [ -n "${MODEL_SHA256:-}" ]; then
        echo "$MODEL_SHA256  $MODEL"
    else
        sha256sum "$MODEL"
    fi
    echo "kv=$KV drafter=$DRAFTER spec=$SPEC max_running=$MAX_RUNNING max_context=$MAX_CONTEXT repetitions=$REPETITIONS"
    nvidia-smi --query-gpu=name,memory.total,driver_version,power.limit --format=csv,noheader
    free -h
    "$BENCH" --model "$MODEL" -t conv,struct,prose,grammar -p 16384 -r "$REPETITIONS" --seed 42 -- \
        --max-context "$MAX_CONTEXT" --max-running "$MAX_RUNNING" --kv "$KV" \
        --drafter "$DRAFTER" --spec "$SPEC" --ple-io direct \
        --vram-reserve-mib 700 --checkpoint-pool-mib 512 --ram-reserve-mib 2048
} 2>&1 | tee "$LOG"
