#!/bin/bash
# Run a matrix of llama-server configurations on one GPU and record decode
# throughput for each.
#
# usage: rtx5060ti-matrix-bench.sh <config-file> <results.jsonl> [port]
#
# The config file holds one configuration per line:
#
#   <label> | <model-path> | <extra llama-server args...>
#
# Lines starting with # are ignored. The script starts llama-server with the
# given arguments, waits for /health, measures single-stream decode and
# (optionally) vision through scripts/benchmarks/rtx5060ti-live-check.py, then
# stops the server. One JSON object per configuration is appended to the
# results file.
#
# The caller is responsible for making sure the GPU is free: this script does
# not stop any existing service.

set -u

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

CONFIG_FILE="${1:?config file required}"
RESULTS="${2:?results file required}"
PORT="${3:-8090}"

# "-" reads the configuration from stdin, so the whole benchmark can be piped
# to the host in one step without writing a config file there.
if [ "$CONFIG_FILE" = "-" ]; then
    CONFIG_FILE="$(mktemp)"
    trap 'rm -f "$CONFIG_FILE"' EXIT
    cat > "$CONFIG_FILE"
fi

BIN="${LLAMA_SERVER_BIN:-$HOME/Repos/llama-mst/build/bin/llama-server}"
LOG_DIR="${BENCH_LOG_DIR:-$HOME/bench/logs}"
CHECK="${LIVE_CHECK:-$SCRIPT_DIR/rtx5060ti-live-check.py}"
NPREDICT="${BENCH_NPREDICT:-1024}"
VISION="${BENCH_VISION:-0}"
REPS="${BENCH_REPS:-1}"
# Concurrency measurement: number of simultaneous clients and tokens each.
AGG_CLIENTS="${BENCH_AGG_CLIENTS:-0}"
AGG_TOKENS="${BENCH_AGG_TOKENS:-512}"

mkdir -p "$LOG_DIR"

while IFS='|' read -r label model extra; do
    case "$label" in ''|\#*) continue ;; esac
    label="$(echo "$label" | xargs)"
    model="$(echo "$model" | xargs)"
    extra="$(echo "$extra" | xargs)"
    [ -z "$label" ] && continue

    log="$LOG_DIR/matrix-$label.log"
    echo "=== $label ===" >&2
    # shellcheck disable=SC2086
    "$BIN" -m "$model" --host 127.0.0.1 --port "$PORT" --no-webui $extra > "$log" 2>&1 &
    spid=$!

    ready=0
    for _ in $(seq 1 600); do
        if curl -s -m 2 "http://127.0.0.1:$PORT/health" | grep -q '"ok"'; then
            ready=1
            break
        fi
        if ! kill -0 "$spid" 2>/dev/null; then
            echo "{\"label\": \"$label\", \"error\": \"server died during load\"}" >> "$RESULTS"
            tail -5 "$log" >&2
            break
        fi
        sleep 1
    done

    if [ "$ready" = "1" ]; then
        vram=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits 2>/dev/null | head -1)
        for rep in $(seq 1 "$REPS"); do
            python3 "$CHECK" single "http://127.0.0.1:$PORT" "$NPREDICT" \
                | python3 -c 'import json,sys; d=json.loads(sys.stdin.readline()); d["label"]="'"$label"'"; d["rep"]='"$rep"'; d["vram_mib"]='"$vram"'; print(json.dumps(d))' \
                >> "$RESULTS"
            if [ "$AGG_CLIENTS" -gt 0 ]; then
                python3 "$CHECK" agg "http://127.0.0.1:$PORT" "$AGG_CLIENTS" "$AGG_TOKENS" \
                    | python3 -c 'import json,sys; d=json.loads(sys.stdin.readline()); d["label"]="'"$label"'"; d["rep"]='"$rep"'; print(json.dumps(d))' \
                    >> "$RESULTS"
            fi
        done
        if [ "$VISION" = "1" ]; then
            python3 "$CHECK" vision "http://127.0.0.1:$PORT" \
                | python3 -c 'import json,sys; d=json.loads(sys.stdin.readline()); d["label"]="'"$label"'"; print(json.dumps(d))' \
                >> "$RESULTS"
        fi
    fi

    kill "$spid" 2>/dev/null
    wait "$spid" 2>/dev/null
    sleep 3
done < "$CONFIG_FILE"
