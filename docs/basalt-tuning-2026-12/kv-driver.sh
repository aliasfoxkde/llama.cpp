#!/bin/bash
# KV int8 vs nvfp4 sweep. Usage: kv-driver.sh BEST_DMTPSPEC
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/kv-results.txt"
ORIG_PACK="$HOME/Models/basalt-qwen4/Qwen4-35B-A3B-NVFP4.basalt"
DMTP_PACK="$HOME/Models/basalt-qwen4-dmtp/Qwen4-35B-A3B-NVFP4-DMTP.basalt"
BEST=${1:-7}
cp -a "$CFG" "$CFG.pre-kv-sweep"
setcfg() { # spec drafter pack kv
  python3 - "$@" <<PY
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p))
d["engine"]["spec"]=int(sys.argv[1]); d["engine"]["drafter"]=sys.argv[2]
d["models"][0]["model"]=sys.argv[3]; d["models"][0]["kv"]=sys.argv[4]
d["models"][0]["max-running"]=8
d["models"][0]["reasoning-effort"]="none"
json.dump(d,open(p,"w"),indent=2)
PY
}
restore() {
  cp -a "$CFG.pre-kv-sweep" "$CFG"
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
      journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "\[server\] (Turbo|error)|load: kv|draft" | head -8 >> "$OUT"
      return 0
    fi
    if ! systemctl --user is-active basalt-qwen4.service >/dev/null 2>&1; then
      echo "FAILED-TO-START $1" >> "$OUT"; journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | tail -30 >> "$OUT"; return 1
    fi
  done
  echo "TIMEOUT $1" >> "$OUT"; return 1
}
overhead() { # label
  echo "-- overhead $1 $(date)" >> "$OUT"
  nvidia-smi --query-gpu=name,memory.used,memory.total,utilization.gpu,power.draw,temperature.gpu --format=csv,noheader >> "$OUT" 2>&1
  ENG=$(pgrep -f "bin/basalt --serve" | head -1); [ -n "$ENG" ] && ps -o pid,rss,vsz,pcpu -p "$ENG" >> "$OUT" 2>&1
  free -m | sed -n 1,2p >> "$OUT"
}
bench() {
  echo "== $1 conc=$2 $(date)" >> "$OUT"
  MAXTOK=1024 ROUNDS=$3 timeout 600 python3 scripts/70-concurrency-bench.py "$2" >> "$OUT" 2>&1 || echo "BENCH FAILED $1" >> "$OUT"
}
runone() { # label spec drafter pack kv
  setcfg "$2" "$3" "$4" "$5"
  if restart_wait "$1"; then overhead "$1"; bench "$1" 1 2; bench "$1" 4 2; overhead "$1-after-bench"; fi
}
: > "$OUT"
echo "KV sweep start $(date) best-dmtp-spec=$BEST" >> "$OUT"
echo "documented: dflash2 spec7 c4 int8 744-757, nvfp4 722; c1 warm all ~390-420" >> "$OUT"
runone "dflash2 spec=7 kv=int8" 7 dflash2 "$ORIG_PACK" int8
runone "dflash2 spec=7 kv=nvfp4" 7 dflash2 "$ORIG_PACK" nvfp4
runone "dmtp spec=$BEST kv=int8" "$BEST" dmtp "$DMTP_PACK" int8
runone "dmtp spec=$BEST kv=nvfp4" "$BEST" dmtp "$DMTP_PACK" nvfp4
echo "KV SWEEP COMPLETE $(date)" >> "$OUT"
