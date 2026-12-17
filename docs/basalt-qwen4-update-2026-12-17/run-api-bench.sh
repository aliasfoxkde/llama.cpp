#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
    echo "usage: $0 CONFIG LABEL [PORT]" >&2
    exit 2
fi

CONFIG="$1"
LABEL="$2"
PORT="${3:-8090}"
ENGINE_DIR="${ENGINE_DIR:-$HOME/basalt-qwen4-next/releases/0.8.0/basalt-v0.8.0-linux-x64}"
HARNESS="${HARNESS:-$HOME/basalt-qwen4-next/harness}"
OUT="${OUT:-$HOME/basalt-qwen4-next/results}"
UNIT="basalt-qwen4-test-${LABEL//[^a-zA-Z0-9_.-]/-}"
BASE="http://127.0.0.1:$PORT"

if systemctl --user is-active --quiet basalt-qwen4.service; then
    echo "Refusing to start a second GPU server while basalt-qwen4.service is active." >&2
    exit 1
fi
if systemctl --user is-active --quiet llama-proxy.service; then
    if ! curl -fsS http://127.0.0.1:8082/status | python3 -c 'import json,sys; d=json.load(sys.stdin).get("proxy",{}); sys.exit(0 if d.get("active",0)==0 and d.get("waiting",0)==0 else 1)'; then
        echo "Refusing to benchmark while the production proxy has active or queued requests." >&2
        exit 1
    fi
else
    echo "Production proxy is stopped for the maintenance run."
fi

mkdir -p "$OUT"
systemd-run --user --unit="$UNIT" --collect --property=Restart=no \
    --property=KillMode=control-group "$ENGINE_DIR/bin/basalt" serve --config "$CONFIG"
cleanup() {
    systemctl --user stop "$UNIT" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

ready=0
for _ in $(seq 1 180); do
    if curl -fsS "$BASE/v1/status" | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("loaded") is True else 1)' 2>/dev/null; then
        ready=1
        break
    fi
    sleep 2
done
if [ "$ready" -ne 1 ]; then
    journalctl --user -u "$UNIT" --no-pager -n 100 >&2
    echo "Test server did not become ready." >&2
    exit 1
fi

python3 "$HARNESS/compare.py" --base "$BASE" --model Turbo \
    --label "${LABEL}-none" --reasoning-effort none --max-tokens 768 --repeat 2 --out "$OUT"
python3 "$HARNESS/compare.py" --base "$BASE" --model Turbo \
    --label "${LABEL}-xhigh" --reasoning-effort xhigh --max-tokens 768 --repeat 2 --out "$OUT"
python3 "$HARNESS/throughput.py" --base "$BASE" --model Turbo \
    --label "$LABEL" --concurrency 1 2 4 --rounds 2 --max-tokens 1024 --out "$OUT"

cleanup
trap - EXIT INT TERM
journalctl --user -u "$UNIT" --no-pager -n 80 > "$OUT/${LABEL}-server.log"
echo "saved $OUT/${LABEL}-server.log"
