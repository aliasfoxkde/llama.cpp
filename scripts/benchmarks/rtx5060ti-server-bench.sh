#!/bin/bash
# Controlled llama-server decode benchmark for a single GPU (RTX 5060 Ti by default).
#
# usage: rtx5060ti-server-bench.sh <label> <model.gguf> <port> [extra llama-server args...]
#
# Starts llama-server, waits for /health, issues one fixed-prompt completion of
# 128 tokens at temperature 0, records load time / prompt tps / decode tps and
# the speculative-decoding acceptance counters, then shuts the server down.
# One JSON object per line on stdout.

set -u

LABEL="${1:?label required}"
MODEL="${2:?model path required}"
PORT="${3:?port required}"
shift 3

BIN="${LLAMA_SERVER_BIN:-/home/mkinney/Repos/llama.cpp/build-cuda-new/bin/llama-server}"
LOG_DIR="${BENCH_LOG_DIR:-/home/mkinney/bench/logs}"
CTX="${BENCH_CTX:-4096}"
THREADS="${BENCH_THREADS:-16}"
NPRED="${BENCH_NPRED:-128}"
REPS="${BENCH_REPS:-1}"

mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/$LABEL.log"

PROMPT="You are a systems engineer. Explain, in detail, how speculative decoding with a multi-token prediction head reduces latency for a mixture-of-experts autoregressive decoder running on a single consumer GPU. Cover the acceptance-rate math, the batched verify step, and when amortization fails."

START=$(date +%s.%N)
"$BIN" -m "$MODEL" --host 127.0.0.1 --port "$PORT" --no-webui \
    -c "$CTX" -ngl 99 -fa on -t "$THREADS" "$@" > "$LOG" 2>&1 &
SPID=$!

for _ in $(seq 1 900); do
    if curl -s -m 2 "http://127.0.0.1:$PORT/health" | grep -q '"ok"'; then
        break
    fi
    if ! kill -0 "$SPID" 2>/dev/null; then
        echo "{\"label\":\"$LABEL\",\"error\":\"server died during load\"}"
        tail -20 "$LOG"
        exit 1
    fi
    sleep 1
done

if ! curl -s -m 2 "http://127.0.0.1:$PORT/health" | grep -q '"ok"'; then
    echo "{\"label\":\"$LABEL\",\"error\":\"server never became ready\"}"
    kill "$SPID" 2>/dev/null
    exit 1
fi

READY=$(date +%s.%N)
LOAD=$(awk "BEGIN{printf \"%.1f\", $READY - $START}")

PAYLOAD=$(python3 -c 'import json,sys; print(json.dumps({"prompt": sys.argv[1], "n_predict": int(sys.argv[2]), "temperature": 0, "seed": 42, "cache_prompt": False, "stream": False}))' "$PROMPT" "$NPRED")

VRAM=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits | head -1)

for rep in $(seq 1 "$REPS"); do
curl -s -m 900 "http://127.0.0.1:$PORT/completion" \
    -H "Content-Type: application/json" -d "$PAYLOAD" \
| python3 -c '
import json, sys
label, load, rep, vram = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
try:
    d = json.load(sys.stdin)
except Exception as exc:
    print(json.dumps({"label": label, "error": "bad json: %s" % exc}))
    sys.exit(0)
t = d.get("timings", {}) or {}
out = {
    "label": label,
    "rep": rep,
    "load_s": float(load),
    "vram_mib": int(vram),
    "prompt_n": t.get("prompt_n"),
    "prompt_tps": round(t.get("prompt_per_second", 0), 2),
    "pred_n": t.get("predicted_n"),
    "pred_tps": round(t.get("predicted_per_second", 0), 2),
    "draft_n": t.get("draft_n"),
    "draft_n_accepted": t.get("draft_n_accepted"),
    "sample": (d.get("content", "") or "")[:60],
}
print(json.dumps(out))
' "$LABEL" "$LOAD" "$rep" "$VRAM"
done

# speculative-decoding acceptance stats are only in the server log
grep -o "draft acceptance = .*" "$LOG" | tail -"$REPS" | sed "s/^/{\"label\": \"$LABEL\", \"$/"

kill "$SPID" 2>/dev/null
wait "$SPID" 2>/dev/null
exit 0
