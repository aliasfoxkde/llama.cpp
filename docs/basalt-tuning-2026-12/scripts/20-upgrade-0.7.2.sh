#!/bin/bash
# Phase 3: repoint basalt-qwen4 unit at staged 0.7.2. Dry-run unless --apply.
# Keeps same config path; refuses if proxy queue non-empty or 0.7.2 missing.
set -euo pipefail
NEW="$HOME/.local/share/basalt/0.7.2/basalt-v0.7.2-linux-x64"
UNIT="$HOME/.config/systemd/user/basalt-qwen4.service"
[ -x "$NEW/bin/basalt" ] || { echo "0.7.2 not staged at $NEW"; exit 1; }
"$NEW/bin/basalt" --version
WAITING=$(curl -s -m 5 http://127.0.0.1:8082/status | sed -n 's/.*"waiting": \([0-9]*\).*/\1/p' | head -1)
echo "proxy waiting=$WAITING"
if [ "${1:-}" != "--apply" ]; then echo "DRY-RUN ok (queue check only)"; exit 0; fi
[ "${WAITING:-1}" = "0" ] || { echo "queue not empty - aborting restart"; exit 1; }
cp -a "$UNIT" "$UNIT.pre-0.7.2"
sed -i "s|0\.7\.1/basalt-v0\.7\.1-linux-x64|0.7.2/basalt-v0.7.2-linux-x64|g" "$UNIT"
systemctl --user daemon-reload
systemctl --user restart basalt-qwen4.service
for i in $(seq 1 30); do
  sleep 2
  V=$(curl -s -m 3 http://127.0.0.1:8080/props 2>/dev/null | sed -n 's/.*"version": "\([^"]*\)".*/\1/p' | tail -1)
  [ "$V" = "0.7.2" ] && break
done
curl -s -m 5 http://127.0.0.1:8080/props | head -c 500; echo
