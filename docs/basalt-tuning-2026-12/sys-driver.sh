#!/bin/bash
set -uo pipefail
cd "$HOME/basalt-update-2026-12-10"
OUT="$HOME/basalt-update-2026-12-10/sys-results.txt"
SUDO() { printf "%s\n" "" | sudo -S "$@" >/dev/null 2>&1; }
gov() { for f in /sys/devices/system/cpu/cpufreq/policy*/scaling_governor; do printf "%s\n" "" | sudo -S sh -c "echo $1 > $f" >/dev/null 2>&1; done; }
restore_all() { gov powersave; SUDO sysctl -w vm.swappiness=60; SUDO nvidia-smi -pl 180; }
trap restore_all EXIT
snap() {
  echo "-- snap $1 gov=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor) swappiness=$(sysctl -n vm.swappiness) powerlimit=$(nvidia-smi --query-gpu=power.limit --format=csv,noheader)" >> "$OUT"
  nvidia-smi --query-gpu=temperature.gpu,power.draw,clocks.sm,clocks.mem --format=csv,noheader >> "$OUT" 2>&1
}
runarm() { # label
  echo "===== $1 $(date)" >> "$OUT"; snap "$1"
  C1ONLY=1 timeout 1200 python3 opt.py "$1" >> "$OUT" 2>&1 || echo "SYSRUN FAILED $1" >> "$OUT"
  snap "$1-after"
}
: > "$OUT"; echo "sys A/B start $(date)" >> "$OUT"
restore_all; runarm SYS-BASE
gov performance; runarm SYS-GOVPERF
gov powersave; SUDO sysctl -w vm.swappiness=10; runarm SYS-SWAP10
restore_all; SUDO nvidia-smi -pl 198; runarm SYS-POWER198
SUDO nvidia-smi -pl 198; gov performance; SUDO sysctl -w vm.swappiness=10; runarm SYS-COMBO
restore_all
echo "SYS SWEEP COMPLETE $(date)" >> "$OUT"
