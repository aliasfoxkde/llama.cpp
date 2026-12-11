#!/bin/bash
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
OUT="$HOME/basalt-update-2026-12-10/probe-results.txt"
ORIG_PACK="$HOME/Models/basalt-qwen4/Qwen4-35B-A3B-NVFP4.basalt"
DMTP_PACK="$HOME/Models/basalt-qwen4-dmtp/Qwen4-35B-A3B-NVFP4-DMTP.basalt"
BEST=${1:-8}
cp -a "$CFG" "$CFG.pre-probe-sweep"
setcfg() { # spec drafter pack label
  python3 - "$@" <<PY
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p))
d["engine"]["spec"]=int(sys.argv[1]); d["engine"]["drafter"]=sys.argv[2]; d["engine"]["decode-timing"]=True
d["models"][0]["model"]=sys.argv[3]; d["models"][0]["kv"]="int8"; d["models"][0]["max-running"]=8
d["models"][0]["reasoning-effort"]="none"
json.dump(d,open(p,"w"),indent=2)
PY
}
restore() {
  cp -a "$CFG.pre-probe-sweep" "$CFG"
  systemctl --user restart basalt-qwen4.service 2>/dev/null
  echo "RESTORED $(date)" >> "$OUT"
}
trap restore EXIT
runone() { # label spec drafter pack
  setcfg "$2" "$3" "$4"
  T0=$(date +%H:%M:%S); systemctl --user restart basalt-qwen4.service
  ok=0
  for i in $(seq 1 60); do sleep 2
    if journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded"; then ok=1; break; fi
    systemctl --user is-active basalt-qwen4.service >/dev/null 2>&1 || break
  done
  echo "===== PROBE $1 start $(date) ok=$ok =====" >> "$OUT"
  [ $ok = 1 ] || { journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | tail -30 >> "$OUT"; return; }
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "\[server\] (Turbo|error)" | head -2 >> "$OUT"
  timeout 900 python3 probe.py >> "$OUT" 2>&1 || echo "PROBE PY FAILED $1" >> "$OUT"
  echo "-- decode-timing journal lines ($1, count + sample) --" >> "$OUT"
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -c -E "decode timing|decode host" >> "$OUT" || true
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "decode timing|decode host" | head -6 >> "$OUT" || true
  echo "-- engine.log decode lines --" >> "$OUT"
  grep -h -E "decode timing|decode host" ~/.cache/basalt/*/engine.log 2>/dev/null | tail -6 >> "$OUT" || true
  echo "-- done lines sample ($1) --" >> "$OUT"
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "done .*tg=" | tail -8 >> "$OUT" || true
}
: > "$OUT"
echo "probe sweep start $(date) best=$BEST (decode-timing on; COUNT-c1, PROSE-c1, BURST-c4 with /slots polling)" >> "$OUT"
runone "dflash2 spec=7 decode-timing" 7 dflash2 "$ORIG_PACK"
runone "dmtp spec=$BEST decode-timing" "$BEST" dmtp "$DMTP_PACK"
echo "PROBE SWEEP COMPLETE $(date)" >> "$OUT"
