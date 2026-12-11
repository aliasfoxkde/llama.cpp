#!/bin/bash
# Smoke bench against :8082 (proxy) or :8080. Read-only w.r.t. config.
# Records timings/finish reasons; 4096-token output must NOT end in length.
set -euo pipefail
BASE="${BASE:-http://127.0.0.1:8082}"
run() {
  local name="$1" max="$2" prompt="$3"
  echo "== $name (max_tokens=$max)"
  curl -s -m 600 "$BASE/v1/chat/completions" -H 'Content-Type: application/json' -d "{
    \"model\": \"Turbo\", \"max_tokens\": $max,
    \"messages\": [{\"role\": \"user\", \"content\": \"$prompt\"}]}" \
  | python3 -c 'import sys,json; d=json.load(sys.stdin); c=d.get("choices",[{}])[0]; print("finish:",c.get("finish_reason"),"usage:",d.get("usage"))' 2>/dev/null || echo "request failed"
}
run short 256 'Reply with the single word: ok'
run long-output 4096 'Write a detailed numbered list of 60 Python stdlib modules, one line each, then stop.'
run toolish 512 'Call the tool? No tools here: just output JSON {"a":1,"b":[1,2,3]} and nothing else.'
run sampling-default 512 'Explain in two sentences what a KV cache is.'
echo "== proxy status"; curl -s -m 5 http://127.0.0.1:8082/status | head -c 700; echo
echo "== RAM warnings last 10m"; journalctl --user -u basalt-qwen4.service --since "-10 min" --no-pager 2>/dev/null | grep -c "RAM low" || true
