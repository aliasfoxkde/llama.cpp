#!/bin/bash
# Phase 1: raise proxy output ceiling 2048 -> 8192. Dry-run unless --apply.
# Restarts ONLY llama-proxy; Basalt engine/GPU untouched.
set -euo pipefail
DROPIN="$HOME/.config/systemd/user/llama-proxy.service.d/95-output-ceiling-8192.conf"
mkdir -p "$(dirname "$DROPIN")"
cat > "$DROPIN.tmp" <<'EOF'
[Service]
# 2026-12-10: ceiling was 2048 (80-output-ceiling.conf), which truncated
# large tool-call arguments at finish=length. Basalt itself is uncapped.
Environment=LLAMA_PROXY_OUTPUT_CAP_CEILING=8192
Environment=LLAMA_PROXY_LARGE_PROMPT_MAX_TOKENS=8192
Environment=LLAMA_PROXY_QUEUE_WAIT_SECONDS=300
EOF
if [ "${1:-}" != "--apply" ]; then
  echo "DRY-RUN would install: $DROPIN"; cat "$DROPIN.tmp"; rm -f "$DROPIN.tmp"; exit 0
fi
mv "$DROPIN.tmp" "$DROPIN"
systemctl --user daemon-reload
systemctl --user restart llama-proxy.service
sleep 2
curl -s -m 5 http://127.0.0.1:8082/status | head -c 600; echo
systemctl --user is-active basalt-qwen4.service llama-proxy.service
