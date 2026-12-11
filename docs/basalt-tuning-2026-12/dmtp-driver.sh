#!/bin/bash
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/dmtp-results.txt"
ORIG_PACK="$HOME/Models/basalt-qwen4/Qwen4-35B-A3B-NVFP4.basalt"
DMTP_PACK="$HOME/Models/basalt-qwen4-dmtp/Qwen4-35B-A3B-NVFP4-DMTP.basalt"
STAMP=$(date +%Y%m%d-%H%M%S)
mkdir -p backups/dmtp-$STAMP
cp -a "$CFG" "backups/dmtp-$STAMP/qwen4-v071-optimized.json.pre-dmtp-sweep"
cp -a "$CFG" "$CFG.pre-dmtp-sweep"
setcfg() { # spec drafter pack
  python3 - "$@" <<PY
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p))
d["engine"]["spec"]=int(sys.argv[1]); d["engine"]["drafter"]=sys.argv[2]
d["models"][0]["model"]=sys.argv[3]; d["models"][0]["max-running"]=8
d["models"][0]["reasoning-effort"]="none"
json.dump(d,open(p,"w"),indent=2)
PY
}
restore() {
  cp -a "$CFG.pre-dmtp-sweep" "$CFG"
  systemctl --user restart basalt-qwen4.service 2>/dev/null
  echo "RESTORED prod $(date)" >> "$OUT"
}
trap restore EXIT
restart_wait() { # label
  T0=$(date +%H:%M:%S)
  systemctl --user restart basalt-qwen4.service
  for i in $(seq 1 60); do
    sleep 2
    if journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded"; then
      journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "\[server\] (Turbo|error)" | head -3 >> "$OUT"
      systemctl --user is-active basalt-qwen4.service >> "$OUT" 2>&1 || echo "BASALT NOT ACTIVE $1" >> "$OUT"
      return 0
    fi
    if ! systemctl --user is-active basalt-qwen4.service >/dev/null 2>&1; then
      echo "FAILED-TO-START $1 at $(date)" >> "$OUT"
      journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | tail -40 >> "$OUT"
      return 1
    fi
  done
  echo "TIMEOUT-WAITING $1" >> "$OUT"
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | tail -40 >> "$OUT"
  return 1
}
bench() { # label conc rounds
  echo "== $1 conc=$2 $(date)" >> "$OUT"
  MAXTOK=1024 ROUNDS=$3 timeout 600 python3 scripts/70-concurrency-bench.py "$2" >> "$OUT" 2>&1 || echo "BENCH FAILED $1 c=$2" >> "$OUT"
}
: > "$OUT"
echo "DMTP sweep start $(date) stamp=$STAMP" >> "$OUT"
echo "baseline documented (BENCH.md): dflash2 spec7 c1 warm 404, c4 warm 744; spec6 410/738; spec8 408/734" >> "$OUT"
# wait for proxy queue empty before first restart
for i in $(seq 1 30); do
  W=$(curl -s -m5 http://127.0.0.1:8082/status 2>/dev/null | python3 -c "import sys,json;d=json.load(sys.stdin);print(d[chr(112)+chr(114)+chr(111)+chr(120)+chr(121)][chr(97)+chr(99)+chr(116)+chr(105)+chr(118)+chr(101)]+d[chr(112)+chr(114)+chr(111)+chr(120)+chr(121)][chr(119)+chr(97)+chr(105)+chr(116)+chr(105)+chr(110)+chr(103)])" 2>/dev/null || echo 0)
  [ "$W" = "0" ] && break; sleep 5
done
echo "proxy active+waiting=$W before first restart" >> "$OUT"
setcfg 7 dflash2 "$ORIG_PACK"
if restart_wait "baseline dflash2 spec7"; then
  bench "dflash2 spec=7 BASELINE" 1 2
  bench "dflash2 spec=7 BASELINE" 4 2
fi
for S in 5 6 7 8 9 10 11 12; do
  setcfg $S dmtp "$DMTP_PACK"
  if restart_wait "dmtp spec=$S"; then
    bench "dmtp spec=$S" 1 2
    bench "dmtp spec=$S" 4 2
    echo "-- acceptance sample spec=$S (last done lines) --" >> "$OUT"
    journalctl --user -u basalt-qwen4.service --since "-3 min" --no-pager 2>/dev/null | grep -E "done .*acc=" | tail -6 >> "$OUT" || true
  else
    echo "DMTP spec=$S FAILED-TO-START, aborting remaining specs" >> "$OUT"
    break
  fi
done
echo "DMTP SWEEP COMPLETE $(date)" >> "$OUT"
