#!/usr/bin/env python3
"""Measure the live llama.cpp endpoint as it is currently configured.

usage: rtx5060ti-live-check.py {single|agg|vision} <base-url> [args...]

  single  <url> <n_predict>
  agg     <url> <clients> <n_predict>
  vision  <url> <image-path>

Prints one JSON object per measurement to stdout.
"""
import base64
import json
import mimetypes
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path


def emit(obj):
    sys.stdout.write(json.dumps(obj) + "\n")
    sys.stdout.flush()


def post(url, payload, timeout=900):
    req = urllib.request.Request(url, data=json.dumps(payload).encode(),
                                 headers={"Content-Type": "application/json"})
    started = time.time()
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        body = json.loads(resp.read())
    return body, time.time() - started


def bench_stream(base, n):
    body, wall = post(f"{base}/completion", {
        "prompt": "Explain in detail how speculative decoding works in llama.cpp.",
        "n_predict": n, "temperature": 0, "seed": 42, "cache_prompt": False})
    timings = body.get("timings", {})
    emit({"label": "single", "path": base, "predicted": timings.get("predicted_n"),
          "tps": timings.get("predicted_per_second"),
          "prompt_tps": timings.get("prompt_per_second"),
          "wall_s": round(wall, 2)})


def bench_aggregate(base, clients, n):
    import threading
    results = [None] * clients

    def worker(index):
        try:
            body, _ = post(f"{base}/completion", {
                "prompt": "Write a detailed explanation of mixture-of-experts decoding.",
                "n_predict": n, "temperature": 0, "seed": 42, "cache_prompt": False})
            timings = body.get("timings", {})
            results[index] = {
                "tps": timings.get("predicted_per_second"),
                "tokens": timings.get("predicted_n"),
            }
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, AttributeError, TypeError) as exc:
            results[index] = {"error": f"ERR:{exc}"}

    threads = [threading.Thread(target=worker, args=(i,)) for i in range(clients)]
    started = time.time()
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join()
    wall = time.time() - started
    rates = [r["tps"] for r in results if r and isinstance(r.get("tps"), (int, float))]
    tokens = sum(r["tokens"] for r in results if r and isinstance(r.get("tokens"), int) and r["tokens"] >= 0)
    # The per-request "predicted_per_second" is measured from the moment a
    # request enters the queue, so requests waiting in the same slot each
    # report a rate that overlaps the others'. Summing them double-counts.
    # Total tokens divided by wall time is the aggregate the server actually
    # delivered.
    emit({"label": "aggregate", "path": base, "clients": clients,
          "per_client_reported_tps": [
              round(r["tps"], 1) if r and isinstance(r.get("tps"), (int, float)) else r.get("error") if r else None
              for r in results
          ],
          "aggregate_tps": round(tokens / wall, 1) if wall > 0 else None,
          "sum_of_reported_tps": round(sum(rates), 1),
          "tokens": tokens, "wall_s": round(wall, 2)})


def bench_vision(base, image_path):
    image = Path(image_path)
    image_type = mimetypes.guess_type(image.name)[0]
    if not image_type or not image_type.startswith("image/"):
        raise ValueError(f"unsupported image type: {image}")
    data = base64.b64encode(image.read_bytes()).decode()
    try:
        body, wall = post(f"{base}/v1/chat/completions", {
            "model": "Turbo",
            "messages": [{"role": "user", "content": [
                {"type": "text", "text": "Read the main headline and summarize the event it reports."},
                {"type": "image_url", "image_url": {"url": f"data:{image_type};base64,{data}"}}]}],
            "max_tokens": 64, "temperature": 0})
        content = body["choices"][0]["message"].get("content") or ""
        emit({"vision": "ok", "path": base, "image": str(image), "wall_s": round(wall, 2), "content": content[:200]})
    except (
        urllib.error.URLError,
        TimeoutError,
        json.JSONDecodeError,
        AttributeError,
        IndexError,
        KeyError,
        TypeError,
    ) as exc:
        emit({"vision": "FAIL", "path": base, "error": str(exc)[:300]})


def main(argv):
    if len(argv) < 3:
        sys.stderr.write(__doc__)
        return 2
    mode, base = argv[1], argv[2]
    if mode == "single":
        bench_stream(base, int(argv[3]))
    elif mode == "agg":
        bench_aggregate(base, int(argv[3]), int(argv[4]))
    elif mode == "vision" and len(argv) == 4:
        bench_vision(base, argv[3])
    else:
        sys.stderr.write(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
