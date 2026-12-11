#!/bin/bash
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/long2-results.txt"
cp -a "$CFG" "$CFG.pre-long2-sweep"
setkv() { python3 - "$1" <<PY
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p)); d["models"][0]["kv"]=sys.argv[1]
json.dump(d,open(p,"w"),indent=2)
PY
}
restore() { cp -a "$CFG.pre-long2-sweep" "$CFG"; systemctl --user restart basalt-qwen4.service 2>/dev/null; echo "RESTORED $(date)" >> "$OUT"; }
trap restore EXIT
snap() {
  nvidia-smi --query-gpu=memory.used,power.draw,temperature.gpu --format=csv,noheader >> "$OUT" 2>&1
  curl -s -m5 http://127.0.0.1:8080/metrics 2>/dev/null | python3 -c "import sys,json;d=json.load(sys.stdin);print(\"expert_slots:\",d.get(\"engine\",{}).get(\"expert_slots\"))" >> "$OUT" 2>&1 || true
  free -m | sed -n 2p >> "$OUT"
}
: > "$OUT"; echo "long2 start $(date) fresh restart per measurement, varied text, 1024tok gen" >> "$OUT"
for KV in int8 nvfp4; do
  for T in 16000 32000 64000; do
    setkv $KV
    T0=$(date "+%Y-%m-%d %H:%M:%S"); systemctl --user restart basalt-qwen4.service
    ok=0
    for i in $(seq 1 60); do sleep 2; journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded" && { ok=1; break; }; done
    echo "== kv=$KV target=$T ok=$ok $(date) pre:" >> "$OUT"; snap
    timeout 1200 python3 long2.py $T "kv-$KV" >> "$OUT" 2>&1 || echo "LONG2 FAILED kv=$KV t=$T" >> "$OUT"
    echo "-- post:" >> "$OUT"; snap
    journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "done .*tg=" | tail -2 >> "$OUT"
  done
done
echo "LONG2 COMPLETE $(date)" >> "$OUT"
