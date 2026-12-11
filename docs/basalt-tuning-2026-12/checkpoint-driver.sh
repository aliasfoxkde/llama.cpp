#!/bin/bash
# checkpoint-pool-mib 512 vs 2048. Usage: checkpoint-driver.sh BEST_DMTPSPEC
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/checkpoint-results.txt"
ORIG_PACK="$HOME/Models/basalt-qwen4/Qwen4-35B-A3B-NVFP4.basalt"
DMTP_PACK="$HOME/Models/basalt-qwen4-dmtp/Qwen4-35B-A3B-NVFP4-DMTP.basalt"
BEST=${1:-8}
cp -a "$CFG" "$CFG.pre-checkpoint-sweep"
setcfg() { # spec drafter pack cp
  python3 - "$@" <<PY
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p))
d["engine"]["spec"]=int(sys.argv[1]); d["engine"]["drafter"]=sys.argv[2]
d["engine"]["checkpoint-pool-mib"]=int(sys.argv[4])
d["models"][0]["model"]=sys.argv[3]; d["models"][0]["kv"]="int8"; d["models"][0]["max-running"]=8
d["models"][0]["reasoning-effort"]="none"
json.dump(d,open(p,"w"),indent=2)
PY
}
restore() {
  cp -a "$CFG.pre-checkpoint-sweep" "$CFG"
  systemctl --user restart basalt-qwen4.service 2>/dev/null
  echo "RESTORED $(date)" >> "$OUT"
}
trap restore EXIT
runone() {
  setcfg "$2" "$3" "$4" "$5"
  T0=$(date +%H:%M:%S); systemctl --user restart basalt-qwen4.service
  ok=0
  for i in $(seq 1 60); do sleep 2
    if journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded"; then ok=1; break; fi
    systemctl --user is-active basalt-qwen4.service >/dev/null 2>&1 || break
  done
  [ $ok = 1 ] || { echo "FAILED $1" >> "$OUT"; journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | tail -20 >> "$OUT"; return; }
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "\[server\] (Turbo|error)" | head -2 >> "$OUT"
  echo "-- overhead $1" >> "$OUT"; free -m | sed -n 2p >> "$OUT"; nvidia-smi --query-gpu=memory.used --format=csv,noheader >> "$OUT" 2>&1
  echo "== $1 conc=1 $(date)" >> "$OUT"; MAXTOK=1024 ROUNDS=2 timeout 600 python3 scripts/70-concurrency-bench.py 1 >> "$OUT" 2>&1 || echo BENCHFAIL >> "$OUT"
  echo "== $1 conc=4 $(date)" >> "$OUT"; MAXTOK=1024 ROUNDS=2 timeout 600 python3 scripts/70-concurrency-bench.py 4 >> "$OUT" 2>&1 || echo BENCHFAIL >> "$OUT"
  free -m | sed -n 2p >> "$OUT"
}
: > "$OUT"
echo "checkpoint sweep start $(date) best=$BEST; documented c4: 512=744-757, 2048=639/719, 4096=648/702 (MemAvail 11.3G->10.5G->10.2G)" >> "$OUT"
runone "dflash2 spec=7 cp=512" 7 dflash2 "$ORIG_PACK" 512
runone "dflash2 spec=7 cp=2048" 7 dflash2 "$ORIG_PACK" 2048
runone "dmtp spec=$BEST cp=512" "$BEST" dmtp "$DMTP_PACK" 512
runone "dmtp spec=$BEST cp=2048" "$BEST" dmtp "$DMTP_PACK" 2048
echo "CHECKPOINT SWEEP COMPLETE $(date)" >> "$OUT"
