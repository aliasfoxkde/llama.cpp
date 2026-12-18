#!/bin/bash
# Concurrency benchmark: N simultaneous streaming clients against one llama-server.
#
# usage: rtx5060ti-concurrency-bench.sh <label> <model.gguf> <port> <n_clients> [extra llama-server args...]
#
# Reports per-client decode t/s and aggregate t/s. MoE decode is memory-bandwidth
# bound, so the point of the test is whether batching multiple sequences in one
# weight pass lifts aggregate throughput above the single-stream number.

set -u

LABEL="${1:?label required}"
MODEL="${2:?model path required}"
PORT="${3:?port required}"
CLIENTS="${4:?n_clients required}"
shift 4

BIN="${LLAMA_SERVER_BIN:-/home/mkinney/Repos/llama.cpp/build-cuda-new/bin/llama-server}"
LOG_DIR="${BENCH_LOG_DIR:-/home/mkinney/bench/logs}"
CTX_PER_SLOT="${BENCH_CTX_PER_SLOT:-8192}"
NPRED="${BENCH_NPRED:-512}"
THREADS="${BENCH_THREADS:-16}"

mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/$LABEL.log"

PROMPT="You are a systems engineer. Explain, in detail, how speculative decoding with a multi-token prediction head reduces latency for a mixture-of-experts autoregressive decoder running on a single consumer GPU. Cover the acceptance-rate math, the batched verify step, and when amortization fails."

CTX=$((CLIENTS * CTX_PER_SLOT))

START=$(date +%s.%N)
"$BIN" -m "$MODEL" --host 127.0.0.1 --port "$PORT" --no-webui \
    -c "$CTX" -np "$CLIENTS" -ngl 99 -fa on -t "$THREADS" "$@" > "$LOG" 2>&1 &
SPID=$!

for _ in $(seq 1 900); do
    if curl -s -m 2 "http://127.0.0.1:$PORT/health" | grep -q '"ok"'; then
        break
    fi
    if ! kill -0 "$SPID" 2>/dev/null; then
        echo "{\"label\": \"$LABEL\", \"error\": \"server died during load\"}"
        tail -20 "$LOG"
        exit 1
    fi
    sleep 1
done

READY=$(date +%s.%N)
LOAD=$(awk "BEGIN{printf \"%.1f\", $READY - $START}")

PAYLOAD=$(python3 -c 'import json,sys; print(json.dumps({"prompt": sys.argv[1], "n_predict": int(sys.argv[2]), "temperature": 0, "seed": 42, "cache_prompt": False, "stream": False}))' "$PROMPT" "$NPRED")

VRAM=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits | head -1)

WSTART=$(date +%s.%N)
CLIENT_PIDS=""
for _ in $(seq 1 "$CLIENTS"); do
    curl -s -m 1800 "http://127.0.0.1:$PORT/completion" \
        -H "Content-Type: application/json" -d "$PAYLOAD" \
        > "$LOG_DIR/$LABEL.client.$_.json" &
    CLIENT_PIDS="$CLIENT_PIDS $!"
done
# wait on the client PIDs only: a bare `wait` would also block on the server,
# which is supposed to keep running until we kill it below.
for pid in $CLIENT_PIDS; do
    wait "$pid"
done
WEND=$(date +%s.%N)

python3 - "$LABEL" "$LOAD" "$CLIENTS" "$NPRED" "$VRAM" "$WSTART" "$WEND" "$LOG_DIR" <<'PY'
import json
import os
import sys

label, load, clients, npred, vram, wstart, wend, logdir = sys.argv[1:9]
clients, npred = int(clients), int(npred)
wall = float(wend) - float(wstart)

per_client_tps = []
tokens_generated = 0
for i in range(1, clients + 1):
    path = os.path.join(logdir, "%s.client.%d.json" % (label, i))
    try:
        with open(path) as fh:
            d = json.load(fh)
        t = d.get("timings", {}) or {}
        rate = t.get("predicted_per_second")
        count = t.get("predicted_n")
        per_client_tps.append(round(rate, 2) if isinstance(rate, (int, float)) else None)
        if isinstance(count, int) and count >= 0:
            tokens_generated += count
    except (OSError, json.JSONDecodeError, TypeError, ValueError):
        per_client_tps.append(None)

print(json.dumps({
    "label": label,
    "clients": clients,
    "n_predict": npred,
    "load_s": float(load),
    "wall_s": round(wall, 2),
    "vram_mib": int(vram),
    "per_client_tps": per_client_tps,
    "tokens_generated": tokens_generated,
    "aggregate_tps": round(tokens_generated / wall, 2) if wall > 0 else None,
}))

for i in range(1, clients + 1):
    os.remove(os.path.join(logdir, "%s.client.%d.json" % (label, i)))
PY

grep -o "draft acceptance = .*" "$LOG" | tail -"$CLIENTS" | sed "s/^/{\"label\": \"$LABEL\", \"$/" || true

kill "$SPID" 2>/dev/null
wait "$SPID" 2>/dev/null
exit 0
