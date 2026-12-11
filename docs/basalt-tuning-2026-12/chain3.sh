#!/bin/bash
set -uo pipefail
cd ~/basalt-update-2026-12-10
echo "chain3 start $(date) version=0.7.3" >> chain3-results.txt
./dmtp-driver.sh; sleep 5
./kv-driver.sh 8; sleep 5
./maxrun-driver.sh 8; sleep 5
./checkpoint-driver.sh 8; sleep 5
./probe-driver.sh 8
echo "CHAIN3-COMPLETE $(date)" >> chain3-results.txt
