#!/bin/bash
# Restore Phase-0 backup + restart affected units. Usage: 40-rollback.sh <backupdir>
set -euo pipefail
B="${1:?backup dir from 00-backup.sh}"
[ -f "$B/qwen4-v071-optimized.json" ] || { echo "bad backup dir"; exit 1; }
cp -a "$B/qwen4-v071-optimized.json" "$HOME/.config/basalt/qwen4-v071-optimized.json"
cp -a "$B/basalt-qwen4.service" "$HOME/.config/systemd/user/basalt-qwen4.service"
rm -f "$HOME/.config/systemd/user/llama-proxy.service.d/95-output-ceiling-8192.conf"
cp -a "$B/llama-proxy.service.d/." "$HOME/.config/systemd/user/llama-proxy.service.d/"
systemctl --user daemon-reload
systemctl --user restart basalt-qwen4.service llama-proxy.service
sleep 3
systemctl --user is-active basalt-qwen4.service llama-proxy.service
curl -s -m 5 http://127.0.0.1:8080/props | head -c 400; echo
