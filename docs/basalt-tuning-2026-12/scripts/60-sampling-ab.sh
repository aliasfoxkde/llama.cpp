#!/bin/bash
# Phase 4 A/B: same prompts at temperature 0.2 / 0.3 / 0.5, seed 42.
# Scores: valid JSON, tool-call shaped output, repetition. Prints raw
# finish reasons + first 200 chars per arm for eyeballing. Needs idle GPU.
set -euo pipefail
BASE="${BASE:-http://127.0.0.1:8080}"
PROMPTS=(
  'Output only a JSON object with keys name,port,opts where opts is a list of 3 strings.'
  'Write a python function add(a,b) in a fenced code block, then one sentence about it.'
  'List 10 primary colors, comma separated, nothing else.'
)
for T in 0.2 0.3 0.5; do
  for i in 0 1 2; do
    echo "== temp=$T prompt=$i"
    curl -s -m 300 "$BASE/v1/chat/completions" -H 'Content-Type: application/json' -d "{
      \"model\": \"Turbo\", \"max_tokens\": 512, \"temperature\": $T,
      \"top_p\": 0.95, \"top_k\": 64, \"min_p\": 0.01, \"seed\": 42,
      \"presence_penalty\": 0,
      \"messages\": [{\"role\": \"user\", \"content\": \"${PROMPTS[$i]}\"}]}" \
    | python3 -c 'import sys,json; d=json.load(sys.stdin); c=d.get("choices",[{}])[0]; t=(c.get("message") or {}).get("content") or ""; print("finish:",c.get("finish_reason"),"len:",len(t)); print(t[:200].replace(chr(10)," | "))' 2>/dev/null || echo FAILED
  done
done
