#!/bin/bash
# Phases 2+4: install proposed config (sampling + RAM caps). Dry-run default.
# Usage: 30-apply-config.sh [--apply] [config.json]
set -euo pipefail
SRC="${2:-$HOME/basalt-update-2026-12-10/config/qwen4-v072-proposed.json}"
DST="$HOME/.config/basalt/qwen4-v071-optimized.json"
python3 -m json.tool "$SRC" > /dev/null || { echo "invalid JSON: $SRC"; exit 1; }
echo "proposed config JSON valid: $SRC"
if [ "${1:-}" != "--apply" ]; then echo "DRY-RUN: would cp to $DST + restart basalt-qwen4"; exit 0; fi
WAITING=$(curl -s -m 5 http://127.0.0.1:8082/status | sed -n 's/.*"waiting": \([0-9]*\).*/\1/p' | head -1)
[ "${WAITING:-1}" = "0" ] || { echo "queue not empty (waiting=$WAITING) - abort"; exit 1; }
cp -a "$DST" "$DST.pre-v072-sampling"
install -m 600 "$SRC" "$DST"
systemctl --user restart basalt-qwen4.service
sleep 3
curl -s -m 5 http://127.0.0.1:8080/props | head -c 800; echo
journalctl --user -u basalt-qwen4.service --since "-2 min" --no-pager | grep -E "Turbo|loaded|RAM|reserve" | head -20 || true
