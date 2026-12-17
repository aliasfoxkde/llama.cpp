#!/usr/bin/env python3
"""Measure serial and concurrent completion throughput through Basalt's API."""

import argparse
import concurrent.futures
import json
import time
import urllib.request
from pathlib import Path


def run_one(base, model, run_id, max_tokens):
    start = 1000 + run_id * 10000
    prompt = (
        f"Count upward from {start} by 1, one number per line as 'item <n>', "
        f"continuing until you reach {start + 399}. No other text."
    )
    body = json.dumps({
        "model": model,
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": max_tokens,
        "temperature": 0,
        "seed": run_id,
    }).encode()
    req = urllib.request.Request(
        base.rstrip("/") + "/v1/chat/completions", data=body,
        headers={"Content-Type": "application/json"},
    )
    started = time.perf_counter()
    with urllib.request.urlopen(req, timeout=900) as res:
        data = json.load(res)
    elapsed = time.perf_counter() - started
    choice = data.get("choices", [{}])[0]
    tokens = data.get("usage", {}).get("completion_tokens", 0)
    return {"elapsed_s": elapsed, "tokens": tokens, "finish": choice.get("finish_reason")}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="http://127.0.0.1:8090")
    ap.add_argument("--model", default="Turbo")
    ap.add_argument("--label", required=True)
    ap.add_argument("--concurrency", type=int, nargs="+", default=[1, 2, 4])
    ap.add_argument("--rounds", type=int, default=2)
    ap.add_argument("--max-tokens", type=int, default=1024)
    ap.add_argument("--out", default="results/basalt-qwen4-2026-12-17")
    args = ap.parse_args()
    path = Path(args.out) / (args.label + "-throughput.jsonl")
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as f:
        for concurrency in args.concurrency:
            for round_id in range(args.rounds):
                ids = [round_id * 100 + i for i in range(concurrency)]
                started = time.perf_counter()
                with concurrent.futures.ThreadPoolExecutor(max_workers=concurrency) as pool:
                    rows = list(pool.map(lambda rid: run_one(args.base, args.model, rid, args.max_tokens), ids))
                wall = time.perf_counter() - started
                tokens = sum(row["tokens"] for row in rows)
                record = {
                    "label": args.label,
                    "concurrency": concurrency,
                    "round": round_id + 1,
                    "wall_s": round(wall, 3),
                    "tokens": tokens,
                    "aggregate_tps": round(tokens / wall, 2) if wall else None,
                    "per_request_tps": [round(row["tokens"] / row["elapsed_s"], 2) if row["elapsed_s"] else None for row in rows],
                    "latency_s": [round(row["elapsed_s"], 3) for row in rows],
                    "finish": [row["finish"] for row in rows],
                }
                f.write(json.dumps(record) + "\n")
                f.flush()
                print(f"c={concurrency} round={round_id + 1}: aggregate={record['aggregate_tps']} tok/s, latencies={record['latency_s']}", flush=True)
    print(f"saved {path}")


if __name__ == "__main__":
    main()
