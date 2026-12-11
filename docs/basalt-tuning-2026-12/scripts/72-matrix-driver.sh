#!/bin/bash
# Matrix driver: maxrun/proxy, checkpoint-pool, MTP specs, KV types.
# Trap restores prod: spec=7 dflash2 kv=int8 checkpoint=512 maxrun=1 proxy=1.
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
CFG="$HOME/.config/basalt/qwen4-v071-optimized.json"
DROPIN="$HOME/.config/systemd/user/llama-proxy.service.d/95-output-ceiling-8096.conf"
OUT="$HOME/basalt-update-2026-12-10/matrix-results.txt"
cp -a "$CFG" "$CFG.prematrix-prod"
setcfg() { # spec drafter kv checkpoint maxrunning
  python3 - "$@" <<'PY'
import json,os,sys
p=os.path.expanduser("~/.config/basalt/qwen4-v071-optimized.json")
d=json.load(open(p))
d["engine"]["spec"]=int(sys.argv[1]); d["engine"]["drafter"]=sys.argv[2]
d["engine"]["checkpoint-pool-mib"]=int(sys.argv[4])
d["models"][0]["kv"]=sys.argv[3]; d["models"][0]["max-running"]=int(sys.argv[5])
json.dump(d,open(p,"w"),indent=2)
PY
}
setproxy() {
  sed -i "s/LLAMA_PROXY_MAX_CONCURRENT_INFERENCES=[0-9]*/LLAMA_PROXY_MAX_CONCURRENT_INFERENCES=$1/" "$DROPIN"
  systemctl --user restart llama-proxy.service
}
restart() {
  T0=$(date +%H:%M:%S)
  systemctl --user restart basalt-qwen4.service
  for i in $(seq 1 45); do
    sleep 2
    journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -q "weights  loaded" && break
  done
  journalctl --user -u basalt-qwen4.service --since "$T0" --no-pager 2>/dev/null | grep -E "\[server\] (Turbo|error|warning:.*refus)" | head -3 >> "$OUT" || true
  systemctl --user is-active basalt-qwen4.service >> "$OUT" 2>&1 || echo "BASALT NOT ACTIVE" >> "$OUT"
  free -m | sed -n 2p >> "$OUT"
}
restore() {
  cp -a "$CFG.prematrix-prod" "$CFG"
  setproxy 1
  systemctl --user restart basalt-qwen4.service
  echo "RESTORED prod $(date)" >> "$OUT"
}
trap restore EXIT
bench() { # label base conc rounds
  echo "== $1 conc=$3 rounds=$4 $(date)" >> "$OUT"
  MAXTOK=1024 ROUNDS=$4 BASEURL=$2 timeout 600 python3 scripts/70-concurrency-bench.py "$3" >> "$OUT" 2>&1 || echo "BENCH FAILED $1" >> "$OUT"
}
: > "$OUT"
echo "PHASE A max-running/proxy combos (bench via proxy :8082)" >> "$OUT"
for MR in 2 4; do
  setcfg 7 dflash2 int8 512 $MR; setproxy $MR; restart
  bench "maxrun=$MR proxy=$MR" http://127.0.0.1:8082 2 1
  bench "maxrun=$MR proxy=$MR" http://127.0.0.1:8082 4 1
  bench "maxrun=$MR proxy=$MR" http://127.0.0.1:8082 8 1
done
echo "PHASE B checkpoint-pool (maxrun=4, direct :8080, conc=4)" >> "$OUT"
for CP in 2048 4096; do
  setcfg 7 dflash2 int8 $CP 4; restart
  bench "checkpoint=$CP" http://127.0.0.1:8080 4 2
done
echo "PHASE C MTP drafter spec sweep (maxrun=4..8 direct)" >> "$OUT"
for S in 2 3 4 5 6 7 8; do
  setcfg $S mtp int8 512 8; restart
  bench "mtp spec=$S" http://127.0.0.1:8080 1 2
  bench "mtp spec=$S" http://127.0.0.1:8080 4 1
done
echo "PHASE D KV cache types (spec7 dflash2 maxrun=8 direct)" >> "$OUT"
for KV in q4_0 k8v4 k8v5 nvfp4; do
  setcfg 7 dflash2 $KV 512 8; restart
  bench "kv=$KV" http://127.0.0.1:8080 1 2
  bench "kv=$KV" http://127.0.0.1:8080 4 1
done
echo "MATRIX COMPLETE $(date)" >> "$OUT"
