#!/usr/bin/env python3
"""Run a small, repeatable behavior and throughput suite against Basalt."""

import argparse
import json
import re
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path


CASES = [
    ("direct", "What is 17 * 23? Reply with just the number."),
    ("instruction", "Return exactly three lowercase words naming primary colors, separated by commas. No other text."),
    ("math", "A store discounts a $80 item by 25%, then adds 8% tax to the discounted price. What is the final price? Show one short calculation and the answer."),
    ("logic", "Ava is older than Bo. Bo is older than Cy. Dee is younger than Cy. List the four people from oldest to youngest."),
    ("code", "In Python, write a function that returns the first duplicate in a list, or None if there is none. Include two minimal assertions."),
    ("summary", "In one sentence, explain why a KV cache speeds up autoregressive decoding."),
    ("multilingual", "Translate 'The meeting starts at noon, but the report is not ready.' into German. Return only the translation."),
    ("reasoning", "A box contains 3 red, 2 blue, and 1 green token. Two are drawn without replacement. What is the probability both are red? Give a reduced fraction."),
    ("loop", "Count from 1 to 12, one number per line, then stop."),
]


def request(base, model, prompt, max_tokens, temperature, seed, reasoning_effort):
    payload = {
        "model": model,
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": max_tokens,
        "temperature": temperature,
        "seed": seed,
        "stream": False,
    }
    if reasoning_effort:
        payload["reasoning_effort"] = reasoning_effort
    body = json.dumps(payload).encode()
    req = urllib.request.Request(
        base.rstrip("/") + "/v1/chat/completions", data=body,
        headers={"Content-Type": "application/json"},
    )
    started = time.perf_counter()
    with urllib.request.urlopen(req, timeout=600) as res:
        data = json.load(res)
    elapsed = time.perf_counter() - started
    choice = data.get("choices", [{}])[0]
    message = choice.get("message", {})
    output = message.get("content") or ""
    usage = data.get("usage", {})
    tokens = usage.get("completion_tokens")
    rate = tokens / elapsed if tokens is not None and elapsed else None
    lines = [re.sub(r"\W+", " ", line.lower()).strip() for line in output.splitlines()]
    lines = [line for line in lines if len(line) >= 12]
    repeated = len(lines) - len(set(lines))
    words = re.findall(r"[a-z0-9]+", output.lower())
    repeated_ngrams = sum(
        words[i:i + 8] == words[i + 8:i + 16]
        for i in range(max(0, len(words) - 15))
    )
    return {
        "elapsed_s": round(elapsed, 3),
        "prompt_tokens": usage.get("prompt_tokens"),
        "completion_tokens": tokens,
        "completion_tps_wall": round(rate, 2) if rate is not None else None,
        "finish_reason": choice.get("finish_reason"),
        "repeated_lines": repeated,
        "repeated_8gram_runs": repeated_ngrams,
        "reasoning_tokens": usage.get("completion_tokens_details", {}).get("reasoning_tokens"),
        "content": output,
        "usage": usage,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="http://127.0.0.1:8080")
    ap.add_argument("--model", default="Turbo")
    ap.add_argument("--label", required=True)
    ap.add_argument("--max-tokens", type=int, default=384)
    ap.add_argument("--temperature", type=float, default=0)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--reasoning-effort", choices=["none", "low", "medium", "high", "xhigh"], default="xhigh")
    ap.add_argument("--repeat", type=int, default=1)
    ap.add_argument("--out", default="results/basalt-qwen4-2026-12-17")
    args = ap.parse_args()

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    path = out / (args.label + ".jsonl")
    with path.open("a", encoding="utf-8") as f:
        for round_id in range(args.repeat):
            for name, prompt in CASES:
                record = {
                    "time": datetime.now(timezone.utc).isoformat(),
                    "label": args.label,
                    "round": round_id + 1,
                    "case": name,
                    "prompt": prompt,
                    "temperature": args.temperature,
                    "seed": args.seed,
                    "reasoning_effort": args.reasoning_effort,
                    **request(args.base, args.model, prompt, args.max_tokens, args.temperature, args.seed, args.reasoning_effort),
                }
                f.write(json.dumps(record, ensure_ascii=True) + "\n")
                f.flush()
                print(f"{name}: {record['elapsed_s']}s, {record['completion_tokens']} tokens, {record['completion_tps_wall']} tok/s, finish={record['finish_reason']}")
    print(f"saved {path}")


if __name__ == "__main__":
    main()
