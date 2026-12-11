#!/bin/bash
# Aggregate throughput vs concurrent sessions 2..16 at MR=16. Usage: threads-driver.sh BEST
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/threads-results.txt"
ORIG_PACK="$HOME/Models/basalt-qwen4/Qwen4-35B-A3B-NVFP4.basalt"
DMTP_PACK="$HOME/Models/basalt-qwen4-dmtp/Qwen4-35B-A3B-NVFP4-DMTP.basalt"
BEST=${1:-8}
cp -a "$CFG" "$CFG.pre-threads-sweep"
setcfg() { # spec drafter pack kv
  python3 - "$@" <<PY
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p))
d["engine"]["spec"]=int(sys.argv[1]); d["engine"]["drafter"]=sys.argv[2]
d["models"][0]["model"]=sys.argv[3]; d["models"][0]["kv"]=sys.argv[4]; d["models"][0]["max-running"]=16
d["models"][0]["reasoning-effort"]="none"
json.dump(d,open(p,"w"),indent=2)
PY
}
restore() {
  cp -a "$CFG.pre-threads-sweep" "$CFG"
  systemctl --user restart basalt-qwen4.service 2>/dev/null
  echo "RESTORED $(date)" >> "$OUT"
}
trap restore EXIT
runone() { # label spec drafter pack kv
  setcfg "$2" "$3" "$4" "$5"
  T0=$(date +%H:%M:%S); systemctl --user restart basalt-qwen4.service
  ok=0
  for i in $(seq 1 60); do sleep 2
    if journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded"; then ok=1; break; fi
    systemctl --user is-active basalt-qwen4.service >/dev/null 2>&1 || break
  done
  echo "===== $1 ok=$ok $(date)" >> "$OUT"
  [ $ok = 1 ] || { journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | tail -25 >> "$OUT"; return; }
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "\[server\] (Turbo|error)" | head -2 >> "$OUT"
  nvidia-smi --query-gpu=memory.used,memory.total,power.draw,temperature.gpu --format=csv,noheader >> "$OUT" 2>&1
  curl -s -m5 http://127.0.0.1:8080/metrics 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); e=d.get(\"engine\",{}); print(\"expert_slots:\", e.get(\"expert_slots\"), \"commit:\", e.get(\"commit\"))" >> "$OUT" 2>&1 || true
  free -m | sed -n 2p >> "$OUT"
  for C in 2 4 8 16; do
    R=1; [ "$C" -le 4 ] && R=2
    echo "== $1 conc=$C rounds=$R $(date)" >> "$OUT"
    MAXTOK=1024 ROUNDS=$R timeout 900 python3 scripts/70-concurrency-bench.py "$C" >> "$OUT" 2>&1 || echo BENCHFAIL >> "$OUT"
  done
  nvidia-smi --query-gpu=memory.used,power.draw,temperature.gpu --format=csv,noheader >> "$OUT" 2>&1
}
: > "$OUT"
echo "threads sweep start $(date) best=$BEST MR=16 direct :8080 1024tok; documented MR48 agg peak c4 ~750 (0.7.2)" >> "$OUT"
runone "dflash2 spec=7 kv=int8 mr=16" 7 dflash2 "$ORIG_PACK" int8
runone "dflash2 spec=7 kv=nvfp4 mr=16" 7 dflash2 "$ORIG_PACK" nvfp4
runone "dmtp spec=$BEST kv=int8 mr=16" "$BEST" dmtp "$DMTP_PACK" int8
echo "THREADS SWEEP COMPLETE $(date)" >> "$OUT"
