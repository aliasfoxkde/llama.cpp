# Plan v2 - Amortyx-centred optimisation (refined 2026-12-11)

Supersedes the earlier sketch in RESULTS-2026-12-11.md where they conflict.
Status: REPORT ONLY. No rollout until approved. Endpoint untouched during research.

## 0. Corrections to the earlier sketch

1. Amortyx is not just a load balancer. Its live hook chain is:
   dedup -> exact_cache -> semantic_cache(Suggest) -> [error_purge] -> context ->
   telemetry -> [batch_planning] -> [compression] -> [cognition], with a router-owned
   batch executor (packing demux), CCR compress-cache-retrieve with an
   amortyx_retrieve tool, TOON tabular codec, RTK-taxonomy tool-result filtering,
   and a codex-ladder of safe deterministic optimisations. (docs/architecture/optimizer.md)
2. Most context modifiers ship OFF by design and promote shadow->canary->active only
   with bench evidence (P1.9 bar). Live config: tier=aggressive (exact+dedup+semantic
   suggest+context-merging+priority batch+CCR+planned grouping+content-aware) but the
   compression dial itself appears absent/off, spec_aware_batching.enabled=false,
   batch_planning is observer-only in production. The work is dial promotion with
   receipts on THIS traffic (omp), not new machinery.
3. amortyx-browser (Playwright-rs) is dormant/not compiled by default. Lightpanda
   (CDP+MCP, Zig) supersedes it for the browser tool plane; do not revive Playwright-rs.
4. Model switching on Fedora is currently vestigial (see section 2), not a working
   mechanism to merely tune.

## 1. Amortyx: what exists, what is gated, what to promote

Wired live today (per optimizer.md decision table + live config):
- dedup (2s follower window; #375 hang fixed 2026-09-12 via post-response hook on
  cache/batch paths), exact_cache, semantic_cache Suggest-only (serving deleted by
  design, non-negotiable #7), context injection, telemetry (always), CCR store
  (live config: enabled, threshold 5000 tok, ttl 168h), planned grouping config,
  batch planner consulted by the router batch executor, spec_parser (flag off).

Gated off / deferred (promotion candidates, in expected-value order):
- compression hook dial (incl. Headroom text/code/JSON compressors, TOON arrays,
  tool_result_filtering, codex_ladder rungs 2-5: keyed tool-result cache,
  stale-result elimination, repeated-instruction compression, session-context
  classification; auto-revert guard exists). Headroom claims 60-95% JSON / 15-20%
  coding-agent reduction - MUST be re-measured on omp-shaped traffic before active.
- spec_aware_batching (spec-file workflow grouping; config present, enabled=false).
- classifier.rs + model_router (deferred P4, unwired) - this is the OpenCodifier
  insertion point (section 3), not a rewrite.
- smart_read (diff-based file summaries, deferred P5; CCR seam it needed now exists).

Savings already instrumented: /api/v1/metrics/savings (live counters; ledger is the
durable truth), routing trail Selection{provider,model,score,policy_score},
holdout allocation (10% control by session hash) - reuse for shadow promotion.

## 2. Single-GPU model switching audit (Fedora)

Current state:
- llama-proxy MANAGE_BACKEND=0: switch_model() refuses; POST /model is dead code for
  the Basalt backend ("managed by systemd; switch it there"). Alias table
  (Turbo/Ultra/Lite/Pro) is legacy llama.cpp GGUF machinery; build_llama_command
  cannot drive Basalt. model_is_servable() honestly advertises only the loaded alias.
- Real switching today = hand-edit ~/.config/basalt/qwen4-v071-optimized.json +
  systemctl restart. Measured cold start: 21-23 s every time (Started -> weights
  loaded), of which ~18 s is streaming 19.6 GiB weights (~1.1 GB/s). CUDA graphs are
  captured by Basalt at load per model/slot-geometry; they are not the bottleneck
  and cannot be pre-built for unloaded models.
- Costs of a switch beyond the 21 s: slot checkpoints and RAM conversation cache are
  lost (disk tier not enabled), expert placement re-learns, in-flight requests die.
- Disk inventory is large (many GGUFs) but VRAM admits exactly one 35B-class model;
  even a 4B model cannot co-reside (Turbo uses 15.1/16.3 GiB).

Improvements (in order):
 a. Default: do not switch. Turbo stays resident; bursts go to T5500/Modal/cloud
    pools via Amortyx instead of evicting the local model.
 b. If switching is needed, Basalt-native multi-model config (models[] list +
    router) with model-cache-mib RAM parking beats systemd restart: parked model
    restores from RAM in seconds vs 21 s SSD reload - feasible only for a small
    secondary model given 32 GiB host RAM (active Turbo host footprint ~20 GiB).
 c. Make the manual path safe/auditable: one switch script (config render from a
    template, flock, drain check via proxy /status active=0, restart, /props verify,
    auto-rollback to previous config on failure, audit log line). Replace the dead
    proxy /model path with an honest 501 pointing at the script, or wire it to call
    the script (admin-auth already exists on the route).
 d. Enable conversation-cache disk tier so switches/restarts do not cold-start
    sessions (0.7.2 feature, survives restart).
 e. Hysteresis: Amortyx-side switch cooldown + predicted-dwell gate (OpenCodifier
    forecast) - never thrash a 21 s switch for a 2-minute fitting need; overflow
    pools absorb the window.
 f. Load-time micro: XMP (see RESULTS Addendum 3) raises the RAM-tier copy
    bandwidth that dominates the 21 s; page-cache warming is irrelevant while the
    copy itself is the cost. Keep MR geometry fixed at 4 so graph shapes are stable.

## 3. OpenCodifier placement (measured: 0.3-1.4 ms/decide, lexical lane loaded)

Design of record: OpenCodifier/docs/INTEGRATION_AMORTYX.md (shadow->advisory->
active, abstain = today's heuristic byte-for-byte, OC never sees keys/prices).
Live state: routing.opencodifier section omitted (disabled); vendored crates in
Amortyx; decision_engine=opencodifier rejected until P17.7/P17.8 drill passes.
Insertion points ranked: (1) Amortyx task_complexity/tool/context/model_selection
decisions replacing char-count heuristics; (2) omp MCP codify_gate for proceed/
escalate at turn boundaries (prevents wasted multi-minute generations - biggest
single win available); (3) proxy admission cost refinement; (4) failure-shape
classification feeding repair policy + /v1/feedback ladder calibration.
Not for: per-token paths, expert placement, replacing exact metadata checks.

## 4. Pools (unchanged from v1, with corrections)

- P0 Fedora: path must unify omp -> Amortyx :8787 -> llama-proxy :8082 -> Basalt
  :8080 (today Amortyx local slot bypasses the proxy at :8080 with a stale model
  name). Proxy telemetry + :8082 dashboard first (tool-call errors are currently
  invisible; see RESULTS plans), then scheduling/cap patch.
- P1 T5500 (192.168.0.203, currently up, turbo-gpu0 healthy): WoL controller +
  frontdoor profile start + idle-off; Amortyx eligibility = health-gated.
- P2 WebGate free tiers (existing Amortyx entries) behind one wrapper; quota-aware.
- P3 Modal burst sidecar (openai_compatible provider, budget-capped) for batch/
  overflow only. P4 cloud fallback as today.
- Tool plane: Lightpanda MCP (supersedes dormant amortyx-browser), Qwen-SVG asset
  generation hosted on burst pools with WebGate preview + Lightpanda verify loop.

## 5. Phased rollout (each phase: docs + commit/push to basalt-tuning-2026-12)

0. Proxy tool-call telemetry + :8082 live dashboard; measure 24 h (no behaviour change).
1. Path unification + OpenCodifier shadow in Amortyx; compression-dial shadow
   measurement on omp traffic (Headroom/CCR/codex-ladder rungs one at a time,
   auto-revert armed).
2. Proxy scheduling/cap patch (cost incl. output, per-session fairness, reserve
   slot, queue-aware ceiling) + switch script + conv-cache disk tier.
3. T5500 WoL provider + saturation drill.
4. Lightpanda MCP service + WebGate embed; omp MCP gating pilot.
5. Qwen-SVG pilot; Modal sidecar; OC advisory->active promotions on evidence.

## 6. Open decisions for the owner

- XMP flip (Fedora BIOS) then re-bench; T5500 WoL enable + MAC.
- Modal account/billing cap. WebGate: evolve Control Center web vs new service.
- Acceptable switch policy: never-switch (pools absorb) vs Basalt-native RAM-park
  for a small secondary model.
