# Plan - Basalt Qwen4 update, 192.168.0.202 (2026-12-10)

Status: APPLIED 2026-12-10 01:56-01:58 CST. Proxy ceiling/large-prompt cap
8096 (queue wait 300s, concurrency pinned back to 1 in the same drop-in),
Basalt upgraded to 0.7.2, proposed config live (temp 0.3, top-p 0.95,
top-k 64, min-p 0.01, seed 42, presence 0; ple-io direct,
resident-budget-gib 9.5, checkpoint-pool-mib 512, ram-reserve 2048).
Verified: /props v0.7.2 with new defaults, bench finish=stop (4096-token
request passed uncapped per proxy log cap_source=client), 0 RAM-low
warnings since restart, MemAvailable ~10 GiB. Extra: 16 GiB swapfile
/home/.swapfile-basalt on the root NVMe (total swap 54 GiB, fstab-persisted;
the unmounted Samsung nvme0n1p1 is an old root fs and was left alone).
Backup of pre-change state: backups/20261210-015658.
Nothing below Phase 0 has been applied. Each phase has a gate + rollback.
Preflight (2026-12-10): backup snapshot taken (backups/20261210-013957),
0.7.2 .venv built, proposed config validated via mock engine + real
flag check, staged 0.7.2 unit verified (`systemd-analyze verify` clean,
2-line path diff), scripts dry-run clean. One incident: a mock-test
`pkill` stopped prod at 01:40 CST; restarted unchanged, recovered 01:40:50
(see AUDIT). Ready for the Phase 1 -> 3 -> 2 -> 4 sequence in a window
with proxy waiting=0.
Apply phases in order; do not combine the version bump with sampling/LoRA
changes in one restart - one variable at a time, measure between.

## Phase 0 - done: stage + backup (no restart)

- [x] Audit (AUDIT.md). [x] Download 0.7.2, verify sha256
  `2fea0afddfc95f6860628905c8001d6bb1e65e4514ff6e923c8cc241346aa04d`, extract
  to `~/.local/share/basalt/0.7.2/`. [x] Download LoRAs:
  AntiSlop-v2 sha256 1a402634...9635, Pi-Agent-v4 2b3c5da5...e867.
- [ ] Before any restart: snapshot live config + units
  (`scripts/00-backup.sh`), confirm /home free space > 10G (now 231G).

## Phase 1 - fix output truncation (proxy only, no Basalt restart)

Root cause: proxy caps at 2048 (AUDIT Finding 1). Change drop-ins
(`scripts/10-apply-output-ceiling.sh`, dry-run by default):

- New drop-in `llama-proxy.service.d/95-output-ceiling-8192.conf`:
  `LLAMA_PROXY_OUTPUT_CAP_CEILING=8192`,
  `LLAMA_PROXY_LARGE_PROMPT_MAX_TOKENS=8192`.
- Raise queue survival: `LLAMA_PROXY_QUEUE_WAIT_SECONDS` 180 -> 300 in
  `70-large-prompt-output-aligned.conf` (a max turn at ~300 t/s is ~27s of
  decode plus ~15-20s prefill; waiters must outlive 1-2 such turns).
- Restart ONLY llama-proxy (backend keeps running, GPU untouched):
  `systemctl --user restart llama-proxy.service`.
- Verify: `curl 127.0.0.1:8082/status` shows output_cap_ceiling 8192;
  send one 4096-token request through :8082, expect finish_reason stop,
  not length. Rollback: delete 95- drop-in, restart proxy (2048 restored).

Expected cost: worst-case slot hold grows; watch queue_timeout in /status.
If timeouts spike, middle option is ceiling 4096 (still 2x today).

## Phase 2 - RAM guard relief (Basalt config, needs restart window)

Goal: stop `RAM critical ... request stopped` by capping the engine's own
growth (AUDIT Finding 2), not by silencing the guard. `ram-reserve-mib 0`
(disables guard) is explicitly NOT recommended.

Proposed additions to the model entry / engine section (0.7.2 keys):
`"ple-io": "direct"` (explicit SSD engram, Finding 3),
`"resident-budget-gib": 9.5` (hard cap on RAM experts, hottest first),
`"checkpoint-pool-mib": 512` (from 4096 default; 1 slot needs little),
`"expert-cache": "auto"` (keep for now).
Keep `"ram-reserve-mib": 2048` (the default) - do NOT raise it: the hard
floor is half the reserve (1024 MiB today), so a 4096 reserve raises the
critical-stop threshold to 2048 MiB while only indirectly reducing tier
size. Cap the tiers instead. Note 0.7.2 also refuses a resident budget
that would breach the floor, naming the largest safe value - if the start
log says so, take its number.
Optionally A/B `--kv nvfp4` later (discussion 93): halves KV VRAM, allows
more expert-cache, small quality cost - measure, do not bundle.

Gate: after restart, `free` shows MemAvailable >= 6 GiB sustained,
journal has no `RAM low` for 1h of representative load, decode t/s and
expert hit% in journal within 10% of baseline (260-350 t/s, hit >=87%).
If decode drops >15%, raise resident-budget-gib to 12 and retest.
Rollback: restore backed-up config, restart unit (0.7.1 handles old config).

## Phase 3 - Basalt 0.7.2 upgrade (restart window, alone)

`scripts/20-upgrade-0.7.2.sh`: point unit WorkingDirectory/ExecStart/python
at `~/.local/share/basalt/0.7.2/basalt-v0.7.2-linux-x64/` (same config file,
config v2 unchanged), `daemon-reload`, restart, verify /props `basalt.version
0.7.2`, run bench script (Phase 6). Keep 0.7.1 tree installed for rollback:
re-point unit back + restart. Schedule when queue is empty
(proxy /status waiting=0) - a restart drops the running+queued requests.
Do Phase 3 BEFORE Phase 2's config caps are judged, or after - but measure
each separately. Recommended order: 1 (proxy) -> 3 (0.7.2) -> 2 (RAM caps).
Do NOT switch to the new MXFP8 pack in 0.7.2: on a 5090 it is slower than
NVFP4 (pp 21.1K vs 32.4K t/s, decode 432/863/346 vs 555/1187/431) and needs
more VRAM; the NVFP4 pack is unchanged and still the default. The 0.7.2
"+30% decode" is at 500-800K context; at 128K expect the lone-request
experts-in-RAM fix (#1248, +8-18% alone) - bench before/after (Phase 6).

## Phase 4 - sampling defaults (config, with Phase 2 restart or its own)

Entry keys (request fields still win): temperature, top-p 0.95, top-k 64,
min-p 0.01, seed 42, presence-penalty 0 (explicit, coding-safe).
Evidence: model-file default is temp 1.0/top-k 20 (Qwen generation_config);
Pi-Agent live evals used temp 0.6 + presence 0 + reasoning-budget 3072,
graders temp 0.0; AntiSlop evals used stock defaults. For agentic coding
the safe band is 0.2-0.5: propose temperature 0.3 as the starting default
and run scripts/60-sampling-ab.sh (same prompts at 0.2/0.3/0.5, fixed seed
42, score JSON validity + tool-call completion + repetition) before
locking. Caveats from 0.7.2 sampling.md: seed reproducibility is exact on
Qwen3.8-27B; on Qwen4 with a block drafter seeded sampled output can still
vary with draft windows unless --reproducible; top_k 64 is the top of the
1..64 narrow sampler band (needed only if more-samplers are ever enabled).

## Phase 5 - template + LoRAs (separate track, NOT in the 0.7.2 restart)

- Chat template: no-op on Basalt (own encoder, AUDIT Finding 5). The
  orangepurple custom_v2 Jinja file belongs to the llama.cpp stack only.
- AntiSlop v2: card claims Basalt `"lora": "file:1.0"`, but stock 0.7.1 AND
  0.7.2 have no lora key/flag (verified in staged tree + binary --help).
  Preflight script tests config acceptance with the mock engine; expect
  refusal. If refused: options are (a) ask author which build, (b) use the
  llama.cpp engram stack with --lora (slower path, own RAM budget), or
  (c) skip. Do not put an untested `lora` key in production config.
- Pi-Agent v4: llama.cpp-only instructions; touches attention/GDN tensors,
  highest risk to speculative acceptance. Same treatment: llama.cpp track
  only, bench offline first. Never stack both LoRAs (untested interaction).

## Phase 6 - verification bench (scripts/50-bench.sh)

Fixed prompt set, run before/after each phase: short chat, structured
JSON/tool call, 32K-context prompt, one coding edit task. Record prefill
t/s, decode t/s, draft acceptance, finish_reason, journal RAM warnings,
proxy /status queue stats. Pass bar: no `length` finishes on <=4096-token
outputs, no RAM-critical in 1h, decode within 10% of Phase 0 baseline
unless the phase explicitly trades speed for RAM (then >=85% + RAM gate).

## Phase 7 - client-side note (no server change)

PUT range errors (Finding 7) and truncated-write retries are client
behaviour: keep chunked writes, exact ranges. Phase 1 removes the
server-side cause; the client guidance stays.

## Rollback (any phase)

scripts/40-rollback.sh restores the timestamped backup from Phase 0
(config, proxy drop-ins, unit) and restarts only the affected unit.
0.7.1 tree, NVFP4 pack and old configs are never deleted by these scripts.
