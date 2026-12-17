#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
    echo "usage: $0 MODEL [SUBMITTER]" >&2
    exit 2
fi

MODEL="$1"
SUBMITTER="${2:-${USER:-local}}"
ENGINE_DIR="${ENGINE_DIR:-$HOME/basalt-qwen4-next/releases/0.8.0/basalt-v0.8.0-linux-x64}"
COMMUNITY_DIR="${COMMUNITY_DIR:-$HOME/basalt-qwen4-next/community}"
mkdir -p "$COMMUNITY_DIR"
"$ENGINE_DIR/bin/basalt-bench" --model "$MODEL" --community \
    --submitter "$SUBMITTER" --community-dir "$COMMUNITY_DIR"
