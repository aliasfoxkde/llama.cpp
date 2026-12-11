# Turbo concurrency + spec bench - 2026-12-10 ~02:04-02:10 CST

Method: scripts/70-concurrency-bench.py against Basalt :8080 direct
(proxy bypassed). Each request: unique counting prompt, max_tokens 2048,
finish=length by design (fixed token count). 2 rounds per level.
Workload is highly structured (near-100% draft acceptance, dl ~7.6) -
best case for drafting; prose runs lower (dl ~1.7, acc ~62% seen in prod).

Speculative drafting in prod: drafter=dflash2, spec=6 (draft budget per
window). Observed dl (tokens/window) 1.7-7.9 depending on output type.

## Concurrency (spec=6, max-running raised temporarily to 8 for c>=2)

| conc | agg tok/s | per-req tok/s | latency 2048 tok |
|---|---|---|---|
| 1 | 415 / 429 | ~422 | 4.9s |
| 2 | 557 / 590 | ~290 | 7.2s |
| 4 | 784 / 754 | ~194 | 10.7s |
| 8 | 741 / 630 | ~86 | 24s |

Aggregate peaks at c=4 (~770 tok/s, 1.8x c=1). c=8 regresses (contention,
GPU 72C). Per-request speed falls monotonically. After bench, prod
restored to max-running=1 (proxy limit also 1): if multi-client
throughput matters more than latency, max-running=4 + proxy limit 4 is
the sweet spot these numbers support.

## Full sweep 2026-12-10 02:12-02:18 (1024-token requests, driver 71-sweep-driver.sh)

Raw log: sweep-results.txt on the Fedora box. Concurrency at spec=7
(max-running=48 for the sweep; stopped at c=16 after 2 consecutive
levels >10% below peak - c=24/32/48 not run):

| conc | agg tok/s | per-req tok/s | latency |
|---|---|---|---|
| 1 | 340 / 404 | ~372 | 2.8s |
| 2 | 591 / 582 | ~296 | 3.5s |
| 3 | 714 / 674 | ~233 | 4.5s |
| 4 | 757 / 744 | ~189 | 5.5s |
| 6 | 685 | 120 | 9.0s |
| 8 | 716 | 91 | 11.4s |
| 12 | 626 | 55 | 19.6s |
| 16 | 603 | 38 | 27.2s |

Peak aggregate at c=4 (~750 tok/s). c=8 answer: ~716 tok/s aggregate,
~91 tok/s per session. Beyond c=4 aggregate declines (c=12: 626,
c=16: 603, latency 27s) - more concurrency only adds latency.

Spec sweep (1024 tok, agg tok/s, warm round):

| spec | c=1 | c=4 |
|---|---|---|
| 2 | 274 | 579 |
| 3 | 315 | 629 |
| 4 | 353 | 677 |
| 5 | 379 | 708/693 |
| 6 | 410 | 738 |
| 7 | 404 | 744 (from Phase A) |
| 8 | 408 | 734 |

Monotonic gains 2->6 (+50% c=1, +28% c=4), then plateau 6/7/8 within
noise. Prod now set to spec=7 (was 6), max-running restored to 1.

## Spec 8 vs spec 6 (2048-token bench, earlier)

| conc | spec=6 agg | spec=8 agg |
|---|---|---|
| 1 | 415 / 429 | 348 (cold) / 420 / 445 / 433 (warm ~439) |
| 4 | 784 / 754 | 778 / 745 |

No meaningful speedup: warm c=1 spec=8 is ~4% ahead (within the
348-445 round variance), c=4 identical. DFlash2 drafts a 7-token block,
so spec>6 buys little here. Kept prod at spec=6.

## c=8 at spec=6 specifically (2026-12-10 02:24)

| max_tokens | agg tok/s | per-req tok/s | latency |
|---|---|---|---|
| 1024 | 645 / 619 / 629 | ~79 | 13.0s |
| 2048 | 748 / 634 | ~87 | 21.9-25.8s |

Compare spec=7 c=8 (1024 tok): 716 agg / 91 per-req. Same within
variance; prod restored to spec=7, max-running=1 after.

## Matrix 2026-12-10 02:41-02:56 (1024 tok; raw: matrix-results.txt)

Max-running/proxy (via proxy, corrected ordering - basalt first, then
daemon-reload + proxy restart; first driver attempt silently stayed at
limit 1 because the proxy env/backend geometry was stale):
- maxrun=2/proxy=2: c2 agg 494/568; c4 (queued 2+2) agg ~597.
- maxrun=4/proxy=4: c4 agg 654/716; c8 agg 754/721.
Proxy overhead vs direct ~5%. Peak aggregate ~750 tok/s at 4 slots.

Checkpoint-pool (direct, c=4, spec7): 512 base ~744-757; 2048: 639/719;
4096: 648/702 - no decode gain (warmup variance), MemAvailable drops
11.3G -> 10.5G -> 10.2G. Keep 512 for decode; larger only helps
multi-turn prefix reuse (not exercised by this bench).

MTP drafter (direct): c1 spec2..8 warm = 172/189/207/217/206/226/183;
c4 = 371/395/382/373/374/348/372. Roughly HALF of DFlash2 (~410 c1,
~740 c4) at every draft size, best-ish spec5 c1 / spec3 c4 within noise.
DFlash2 remains correct choice on one card.

KV types (spec7 dflash2, direct): c1 warm all ~390-420 (k8v4 417-423
on retest, fastest c1). c4 agg: int8 744-757, q4_0 724, nvfp4 722,
k8v5 710, k8v4 403/366/388 CONFIRMED collapse (slots take turns; no
batch windows for k8v4 in 0.7.2). int8 = best measured + best quality.

Best-throughput defaults: dflash2, spec 7, kv int8, checkpoint 512,
max-running 4 + proxy limit 4 (~750 tok/s agg). Prod restored to
max-running=1/proxy=1/spec7/int8/512 after testing.

## Threads 1-16 at best defaults (2026-12-10, via proxy, 1024 tok)

Defaults: max-running=4, proxy limit=4, spec=7, dflash2, kv=int8.
Threads >4 queue in batches of 4 (latency steps ~5.4s per batch).

| threads | agg tok/s | eff per-thread tok/s |
|---|---|---|
| 1 | 430 | 430 |
| 2 | 614 | 308 |
| 3 | 710 | 238 |
| 4 | 740 | 186 |
| 5 | 658 | 177 |
| 6 | 698 | 164 |
| 7 | 734 | 154 |
| 8 | 575-754 | 133 |
| 9 | 710 | 136 |
| 10 | 720 | 127 |
| 11 | 735 | 120 |
| 12 | 754 | 114 |
| 13 | 712 | 111 |
| 14 | 730 | 106 |
| 15 | 737 | 101 |
| 16 | 679 | 80 |

Aggregate plateaus ~700-750 tok/s from 4 threads on; extra threads
only queue. In-slot decode rate at 4-wide is ~186 tok/s per thread.

Prod verified after restore: slots=1, Basalt 0.7.2, spec=6, temp 0.3
top-k 64 min-p 0.01 seed 42, proxy limit 1 ceiling 8096, both active.
