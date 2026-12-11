#!/bin/bash
cd ~/basalt-update-2026-12-10
while pgrep -f "[c]hain3.sh" >/dev/null; do sleep 10; done
sleep 5
./threads-driver.sh 8
echo "CHAIN4-COMPLETE $(date)" >> chain3-results.txt
