#!/usr/bin/env python3
"""Concurrent decode bench against Basalt :8080. Usage: bench.py 1 2 4 8"""
import concurrent.futures, json, os, sys, time, urllib.request

URL = os.environ.get("BASEURL", "http://127.0.0.1:8080") + "/v1/chat/completions"
MAXTOK = int(os.environ.get("MAXTOK", "2048"))
ROUNDS = int(os.environ.get("ROUNDS", "2"))

def one(i):
    start = 1000 + i * 10000
    prompt = (f"Count upward from {start} by 1, one number per line as 'item <n>', "
              f"continuing until you reach {start + 399}. No other text.")
    body = json.dumps({"model": "Turbo", "max_tokens": MAXTOK,
                       "messages": [{"role": "user", "content": prompt}]}).encode()
    req = urllib.request.Request(URL, data=body, headers={"Content-Type": "application/json"})
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=900) as r:
        d = json.load(r)
    dt = time.time() - t0
    c = d["choices"][0]
    return dt, d.get("usage", {}).get("completion_tokens", 0), c.get("finish_reason")

def level(n, rounds=ROUNDS):
    for rnd in range(rounds):
        t0 = time.time()
        with concurrent.futures.ThreadPoolExecutor(max_workers=n) as ex:
            res = list(ex.map(one, [rnd * 100 + k for k in range(n)]))
        wall = time.time() - t0
        toks = sum(r[1] for r in res)
        lat = sorted(r[0] for r in res)
        per = sum(r[1] / r[0] for r in res) / len(res)
        print(f"c={n} round={rnd} wall={wall:.1f}s tokens={toks} agg_tps={toks/wall:.1f} "
              f"per_req_tps={per:.0f} lat_min={lat[0]:.1f} lat_med={lat[len(lat)//2]:.1f} "
              f"lat_max={lat[-1]:.1f} finishes={[r[2] for r in res]}", flush=True)

for n in [int(a) for a in sys.argv[1:]]:
    level(n)
