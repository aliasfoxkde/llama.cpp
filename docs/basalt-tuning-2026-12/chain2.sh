#!/bin/bash
set -uo pipefail
cd ~/basalt-update-2026-12-10
./kv-driver.sh 8; sleep 5
./maxrun-driver.sh 8; sleep 5
./checkpoint-driver.sh 8
echo CHAIN2-COMPLETE $(date) >> chain2-results.txt
