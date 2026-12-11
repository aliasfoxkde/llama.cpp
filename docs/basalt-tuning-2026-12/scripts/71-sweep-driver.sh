#!/bin/bash
# Full sweep driver: Phase A concurrency at spec7, Phase B spec sweep.
# Restores prod config (spec=7, max-running=1) at the end, trap-guarded.
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/sweep-results.txt"
cp -a "$CFG" "$CFG.precursor-prod"
restore() {
  python3 - <<'PY'
import json,os
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p)); d["engine"]["spec"]=7; d["models"][0]["max-running"]=1
json.dump(d,open(p,"w"),indent=2)
PY
  systemctl --user restart basalt-qwen4.service
  echo "RESTORED prod spec=7 max-running=1 $(date)" >> "$OUT"
}
trap restore EXIT
set_spec() {
  python3 - "$1" "$2" <<'PY'
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p)); d["engine"]["spec"]=int(sys.argv[1]); d["models"][0]["max-running"]=int(sys.argv[2])
json.dump(d,open(p,"w"),indent=2)
PY
  T0=$(date +%H:%M:%S)
  systemctl --user restart basalt-qwen4.service
  for i in $(seq 1 45); do
    sleep 2
    if journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded"; then break; fi
  done
  echo "--- spec=$1 max-running=$2 ready $(date)" >> "$OUT"
}
bench() { # spec conc rounds
  echo "== spec=$1 conc=$2 $(date)" >> "$OUT"
  MAXTOK=1024 ROUNDS=$3 timeout 600 python3 scripts/70-concurrency-bench.py "$2" >> "$OUT" 2>&1
}
: > "$OUT"
echo "PHASE A concurrency sweep spec=7 maxtok=1024" >> "$OUT"
set_spec 7 48
PEAK=0; DROPS=0
for C in 1 2 3 4 6 8 12 16 24 32 40 48; do
  R=1; [ "$C" -le 4 ] && R=2
  bench 7 $C $R
  AGG=$(grep "c=$C round=" "$OUT" | tail -1 | sed -n 's/.*agg_tps=\([0-9.]*\).*/\1/p')
  echo "level c=$C agg=$AGG peak=$PEAK drops=$DROPS" >> "$OUT"
  awk -v a="$AGG" -v p="$PEAK" 'BEGIN{exit !(a>p)}' && PEAK=$AGG && DROPS=0 && continue
  awk -v a="$AGG" -v p="$PEAK" 'BEGIN{exit !(a < p*0.90)}' && DROPS=$((DROPS+1)) || DROPS=0
  if [ "$DROPS" -ge 2 ]; then echo "STOPPING sweep at c=$C (2 consecutive drops >10% below peak $PEAK)" >> "$OUT"; break; fi
done
echo "PHASE B spec sweep c=1,4 maxtok=1024" >> "$OUT"
for S in 2 3 4 5 6 8; do
  set_spec $S 8
  bench $S 1 2
  bench $S 4 2
done
echo "SWEEP COMPLETE $(date)" >> "$OUT"
