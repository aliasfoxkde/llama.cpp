#!/bin/bash
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/realworld-results.txt"
cp -a "$CFG" "$CFG.pre-rw-sweep"
setkv() { # kv
  python3 - "$1" <<PY
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p))
d["models"][0]["kv"]=sys.argv[1]
json.dump(d,open(p,"w"),indent=2)
PY
}
restore() { cp -a "$CFG.pre-rw-sweep" "$CFG"; systemctl --user restart basalt-qwen4.service 2>/dev/null; echo "RESTORED $(date)" >> "$OUT"; }
trap restore EXIT
snap() { # label
  echo "-- snap $1 $(date)" >> "$OUT"
  nvidia-smi --query-gpu=memory.used,memory.total,power.draw,temperature.gpu --format=csv,noheader >> "$OUT" 2>&1
  curl -s -m5 http://127.0.0.1:8080/metrics 2>/dev/null | python3 -c "import sys,json;d=json.load(sys.stdin);print(\"expert_slots:\",d.get(\"engine\",{}).get(\"expert_slots\"))" >> "$OUT" 2>&1 || true
  free -m | sed -n 2p >> "$OUT"
}
runarm() { # kv
  setkv "$1"
  T0=$(date "+%Y-%m-%d %H:%M:%S"); systemctl --user restart basalt-qwen4.service
  ok=0
  for i in $(seq 1 60); do sleep 2; journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded" && { ok=1; break; }; done
  echo "===== ARM kv=$1 ok=$ok $(date)" >> "$OUT"
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "\[server\] (Turbo|error)" | head -2 >> "$OUT"
  [ $ok = 1 ] || return
  snap "kv=$1 loaded"
  timeout 2400 python3 realworld.py "kv-$1" >> "$OUT" 2>&1 || echo "RW FAILED kv=$1" >> "$OUT"
  snap "kv=$1 after-workloads"
  echo "-- journal done lines kv=$1 --" >> "$OUT"
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "done .*tg=" >> "$OUT" || true
}
: > "$OUT"
echo "realworld sweep start $(date) config=dflash2 spec8 MR4 (prod), per-request reasoning_effort=none" >> "$OUT"
runarm int8
runarm nvfp4
# default-high arm on int8 (prod reasoning behaviour, unstructured)
setkv int8
T0=$(date "+%Y-%m-%d %H:%M:%S"); systemctl --user restart basalt-qwen4.service
for i in $(seq 1 60); do sleep 2; journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded" && break; done
echo "===== ARM default-high kv=int8 $(date)" >> "$OUT"
DEFAULT_HIGH=1 timeout 1200 python3 realworld.py "kv-int8-HIGH" >> "$OUT" 2>&1 || echo "RW HIGH FAILED" >> "$OUT"
echo "REALWORLD SWEEP COMPLETE $(date)" >> "$OUT"
