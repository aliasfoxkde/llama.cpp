#!/bin/bash
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/opt-results.txt"
BASECFG="$CFG.pre-opt-batch"
cp -a "$CFG" "$BASECFG"
restore() { cp -a "$BASECFG" "$CFG"; systemctl --user restart basalt-qwen4.service 2>/dev/null; echo "RESTORED $(date)" >> "$OUT"; }
trap restore EXIT
restart_wait() {
  local label="$1"; T0=$(date "+%Y-%m-%d %H:%M:%S")
  systemctl --user restart basalt-qwen4.service
  local ok=0
  for i in $(seq 1 90); do sleep 2; journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded" && { ok=1; break; }; systemctl --user is-active basalt-qwen4.service >/dev/null 2>&1 || break; done
  echo "===== $label ok=$ok $(date)" >> "$OUT"
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "\[server\] (Turbo|auto|error)" | head -4 >> "$OUT"
  nvidia-smi --query-gpu=memory.used,power.draw,temperature.gpu --format=csv,noheader >> "$OUT" 2>&1
  curl -s -m5 http://127.0.0.1:8080/metrics 2>/dev/null | python3 -c "import sys,json;d=json.load(sys.stdin);print(\"expert_slots:\",d.get(\"engine\",{}).get(\"expert_slots\"),\"conversation:\",d.get(\"conversation\"))" >> "$OUT" 2>&1 || true
  free -m | sed -n 2p >> "$OUT"
  [ $ok = 1 ]
}
setcfg() { python3 cfgset.py "$BASECFG" "$1" "$2" >> "$OUT" 2>&1; }
: > "$OUT"; echo "opt batch start $(date)" >> "$OUT"
runopt() { local label="$1" over="$2" pops="$3" env="$4"
  setcfg "$over" "$pops"; restart_wait "$label" || { echo "SKIP $label" >> "$OUT"; return; }
  if [ -n "$env" ]; then env $env timeout 1800 python3 opt.py "$label" >> "$OUT" 2>&1; else timeout 1800 python3 opt.py "$label" >> "$OUT" 2>&1; fi
  echo "-- journal done $label --" >> "$OUT"; journalctl --user -u basalt-qwen4.service --since "-4 min" --no-pager 2>/dev/null | grep -E "done .*tg=" | tail -9 >> "$OUT" || true
}
runopt BASE "{}" "" ""
runopt PLE-RAM "{\"engine.ple-io\":\"ram\"}" "" ""
runopt VRAM300 "{\"engine.vram-reserve-mib\":300}" "" ""
runopt RES115 "{\"engine.resident-budget-gib\":11.5}" "" ""
runopt COMBO "{\"engine.ple-io\":\"ram\",\"engine.vram-reserve-mib\":300}" "" ""
runopt KVRES "{\"engine.kv-resident\":20480}" "" ""
runopt MR1 "{\"model.max-running\":1}" "" "C1ONLY=1"
runopt MR2 "{\"model.max-running\":2}" "" "C1ONLY=1"
# Phase 3: long 64k fresh-restart measurements (BASE int8 already in long2-results)
for spec in "PLE-RAM-L64|{\"engine.ple-io\":\"ram\"}" "KVRES-L64|{\"engine.kv-resident\":20480}"; do
  label="${spec%%|*}"; over="${spec#*|}"
  setcfg "$over" ""; restart_wait "$label" || continue
  timeout 1200 python3 long2.py 64000 "int8-$label" >> "$OUT" 2>&1 || echo "LONG FAILED $label" >> "$OUT"
  curl -s -m5 http://127.0.0.1:8080/metrics 2>/dev/null | python3 -c "import sys,json;d=json.load(sys.stdin);print(\"expert_slots-after:\",d.get(\"engine\",{}).get(\"expert_slots\"))" >> "$OUT" 2>&1 || true
  journalctl --user -u basalt-qwen4.service --since "-4 min" --no-pager 2>/dev/null | grep -E "done .*tg=" | tail -2 >> "$OUT" || true
done
# Phase 4: conversation cache off vs on
for spec in "CONV-OFF|{}" "CONV-ON4096|{\"engine.conversation-cache-mib\":4096}"; do
  label="${spec%%|*}"; over="${spec#*|}"
  setcfg "$over" ""; restart_wait "$label" || continue
  timeout 1200 python3 convtest.py "$label" >> "$OUT" 2>&1 || echo "CONV FAILED $label" >> "$OUT"
  curl -s -m5 http://127.0.0.1:8080/metrics 2>/dev/null | python3 -c "import sys,json;d=json.load(sys.stdin);print(\"conversation-after:\",d.get(\"conversation\"))" >> "$OUT" 2>&1 || true
  echo "-- journal park/restore $label --" >> "$OUT"
  journalctl --user -u basalt-qwen4.service --since "-5 min" --no-pager 2>/dev/null | grep -iE "park|restore|conversation cache" | tail -12 >> "$OUT" || true
  journalctl --user -u basalt-qwen4.service --since "-5 min" --no-pager 2>/dev/null | grep -E "done .*tg=" | tail -7 >> "$OUT" || true
done
echo "OPT BATCH COMPLETE $(date)" >> "$OUT"
