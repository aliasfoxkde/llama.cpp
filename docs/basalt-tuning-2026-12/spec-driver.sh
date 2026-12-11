#!/bin/bash
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/dflash-spec-results.txt"
cp -a "$CFG" "$CFG.pre-spec-sweep"
setcfg() {
  python3 - "$1" <<PY
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p))
d["engine"]["spec"]=int(sys.argv[1]); d["engine"]["drafter"]="dflash2"; d["engine"].pop("decode-timing",None)
d["models"][0]["model"]="/home/mkinney/Models/basalt-qwen4/Qwen4-35B-A3B-NVFP4.basalt"
d["models"][0]["kv"]="int8"; d["models"][0]["max-running"]=8; d["models"][0]["reasoning-effort"]="none"
json.dump(d,open(p,"w"),indent=2)
PY
}
restore() { cp -a "$CFG.pre-spec-sweep" "$CFG"; systemctl --user restart basalt-qwen4.service 2>/dev/null; echo "RESTORED $(date)" >> "$OUT"; }
trap restore EXIT
: > "$OUT"; echo "dflash2 spec sweep 0.7.3 start $(date)" >> "$OUT"
for S in 5 6 7 8 9 10 11 12; do
  setcfg $S
  T0=$(date "+%Y-%m-%d %H:%M:%S"); systemctl --user restart basalt-qwen4.service
  ok=0
  for i in $(seq 1 60); do sleep 2; journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded" && { ok=1; break; }; done
  echo "== dflash2 spec=$S ok=$ok $(date)" >> "$OUT"
  [ $ok = 1 ] || continue
  MAXTOK=1024 ROUNDS=2 timeout 600 python3 scripts/70-concurrency-bench.py 1 >> "$OUT" 2>&1
  MAXTOK=1024 ROUNDS=2 timeout 600 python3 scripts/70-concurrency-bench.py 4 >> "$OUT" 2>&1
done
echo "DFLASH SPEC SWEEP COMPLETE $(date)" >> "$OUT"
