#!/bin/bash
# max-running sweep. Usage: maxrun-driver.sh BEST_DMTPSPEC
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/maxrun-results.txt"
ORIG_PACK="$HOME/Models/basalt-qwen4/Qwen4-35B-A3B-NVFP4.basalt"
DMTP_PACK="$HOME/Models/basalt-qwen4-dmtp/Qwen4-35B-A3B-NVFP4-DMTP.basalt"
BEST=${1:-7}
cp -a "$CFG" "$CFG.pre-maxrun-sweep"
setcfg() { # spec drafter pack mr
  python3 - "$@" <<PY
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p))
d["engine"]["spec"]=int(sys.argv[1]); d["engine"]["drafter"]=sys.argv[2]
d["models"][0]["model"]=sys.argv[3]; d["models"][0]["kv"]="int8"
d["models"][0]["max-running"]=int(sys.argv[4])
d["models"][0]["reasoning-effort"]="none"
json.dump(d,open(p,"w"),indent=2)
PY
}
restore() {
  cp -a "$CFG.pre-maxrun-sweep" "$CFG"
  systemctl --user restart basalt-qwen4.service 2>/dev/null
  echo "RESTORED $(date)" >> "$OUT"
}
trap restore EXIT
restart_wait() {
  T0=$(date +%H:%M:%S)
  systemctl --user restart basalt-qwen4.service
  for i in $(seq 1 60); do
    sleep 2
    if journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded"; then
      journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "\[server\] (Turbo|error)" | head -3 >> "$OUT"
      return 0
    fi
    if ! systemctl --user is-active basalt-qwen4.service >/dev/null 2>&1; then
      echo "FAILED $1" >> "$OUT"; journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | tail -30 >> "$OUT"; return 1
    fi
  done
  echo "TIMEOUT $1" >> "$OUT"; return 1
}
bench() {
  echo "== $1 conc=$2 $(date)" >> "$OUT"
  MAXTOK=1024 ROUNDS=$3 timeout 600 python3 scripts/70-concurrency-bench.py "$2" >> "$OUT" 2>&1 || echo "BENCH FAILED $1" >> "$OUT"
}
runone() { # label spec drafter pack mr
  setcfg "$2" "$3" "$4" "$5"
  if restart_wait "$1"; then
    nvidia-smi --query-gpu=memory.used,memory.total,power.draw,temperature.gpu --format=csv,noheader >> "$OUT" 2>&1
    bench "$1" "$5" 2
  fi
}
: > "$OUT"
echo "max-running sweep start $(date) best-dmtp-spec=$BEST (MR 1,2,4,8; bench c=MR, 1024tok, 2 rounds)" >> "$OUT"
echo "documented spec7 MR48: c1 372, c2 594, c3 694, c4 750, c6 685, c8 716; prod MR4/proxy4 peak ~750" >> "$OUT"
for MR in 1 2 4 8; do runone "dflash2 spec=7 mr=$MR" 7 dflash2 "$ORIG_PACK" $MR; done
for MR in 1 2 4 8; do runone "dmtp spec=$BEST mr=$MR" "$BEST" dmtp "$DMTP_PACK" $MR; done
echo "MAXRUN SWEEP COMPLETE $(date)" >> "$OUT"
