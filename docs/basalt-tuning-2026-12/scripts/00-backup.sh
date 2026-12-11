#!/bin/bash
# Snapshot live Basalt/proxy config + units before any change. Read-only.
set -euo pipefail
STAMP=$(date +%Y%m%d-%H%M%S)
DEST="$HOME/basalt-update-2026-12-10/backups/$STAMP"
mkdir -p "$DEST"
cp -a "$HOME/.config/basalt/qwen4-v071-optimized.json" "$DEST/"
cp -a "$HOME/.config/basalt/qwen4-v071-optimized.totals.json" "$DEST/" 2>/dev/null || true
cp -a "$HOME/.config/systemd/user/basalt-qwen4.service" "$DEST/"
cp -a "$HOME/.config/systemd/user/llama-proxy.service.d" "$DEST/llama-proxy.service.d"
systemctl --user cat basalt-qwen4.service > "$DEST/basalt-qwen4.unit.txt" 2>&1 || true
systemctl --user cat llama-proxy.service > "$DEST/llama-proxy.unit.txt" 2>&1 || true
curl -s -m 5 http://127.0.0.1:8080/props > "$DEST/props-before.json" || true
curl -s -m 5 http://127.0.0.1:8082/status > "$DEST/proxy-status-before.json" || true
free -h > "$DEST/free-before.txt"
nvidia-smi --query-gpu=name,memory.total,memory.used,memory.free --format=csv > "$DEST/gpu-before.txt" 2>&1 || true
echo "$DEST"
