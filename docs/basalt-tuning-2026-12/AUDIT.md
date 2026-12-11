# Basalt Qwen4 audit - 192.168.0.202 (fedora), 2026-12-10 ~01:37 CST

Read-only audit. Service was NOT restarted or reconfigured. Both units still `active`
after the audit; 0.7.2 was downloaded and staged only (see Staged).

## Host

- Fedora 44, kernel 7.2.9, i5-13600K (20 threads), 32 GiB RAM, 38 GiB swap
  (8G zram 100% used + 30.7G NVMe swap ~9.3G used).
- GPU: RTX 5060 Ti 16 GB. Basalt engine PID uses 15,046 MiB, GPU util 100%.
- /home on nvme1n1p3 (btrfs) 1.9T, 88% used, 231G free. /nas is NTFS HDD.
  nvme0n1p1 (900G, Samsung 990 EVO Plus) exists but is unmounted - candidate
  NVMe scratch/model disk, needs a mount decision before use.
- Uptime 47 days, load 6-10 (Basalt engine at 245% CPU is most of it).

## Running stack (the path clients actually take)

`client -> llama-proxy :8082 -> basalt serve :8080 (127.0.0.1) -> basalt engine`

- `basalt-qwen4.service` (user unit, enabled): python wrapper
  `serve.server --config ~/.config/basalt/qwen4-v071-optimized.json`, engine
  `~/.local/share/basalt/0.7.1/.../bin/basalt --serve --model
  ~/Models/basalt-qwen4/Qwen4-35B-A3B-NVFP4.basalt (33G) --spec 6 --drafter
  dflash2 --vram-reserve-mib 700 --max-context 131072 --kv int8
  --max-running 1 --vision --gpu 0 --grammar on`.
- `llama-proxy.service` (user unit) on 0.0.0.0:8082 forwards to 127.0.0.1:8080,
  `LLAMA_PROXY_MANAGE_BACKEND=0`, admission limit 1, queue 16, wait 180s.
- `llama-server.service` is DISABLED (old GGUF stack, port 8080 conflict if started).
- /props (live): temp 0.2, top_p 0.95, top_k 20, no min_p, no seed, n_ctx 131072,
  chat_template = "qwen4 encoder" (Basalt's own encoder, NOT Jinja).
- Throughput now: prefill ~5,000-7,000 t/s, decode ~260-350 t/s at 70-107K prompts,
  expert hit 87-100%, draft acceptance 96-100%. 15,756 requests since Dec 7.
- Queue health is poor: proxy /status shows active=1 waiting=7, admission wait
  p50 76s / p95 90s (single slot, very long prompts re-read each turn).

## Finding 1 - output-token truncation (stop_reason: length) - ROOT CAUSE FOUND

Two stacked caps, both 2048, in the PROXY, not Basalt:

- `~/.config/systemd/user/llama-proxy.service.d/80-output-ceiling.conf`:
  `LLAMA_PROXY_OUTPUT_CAP_CEILING=2048` (clamps any client max_tokens > 2048).
- `.../70-large-prompt-output-aligned.conf`:
  `LLAMA_PROXY_LARGE_PROMPT_MAX_TOKENS=2048` (prompts >= 32K tokens).

Basalt itself is uncapped (`n_predict=-1`, max_tokens 0/-1 = rest of context).
So a client asking 8192 still gets truncated at 2048 -> `finish=length` ->
Anthropic `stop_reason: length`, truncated tool-call JSON. This matches the
reported error exactly. Historical note in the drop-in: p99.5 of outputs was
4036 tokens even in Nov, so 2048 truncates ~1% of turns - disproportionately
the big write/edit tool calls.

Fix is a proxy drop-in change (ceiling + large-prompt cap), NOT a Basalt flag.
Trade-off: one slot, so a 8192-token turn holds it ~25-30s longer and waiters
queue behind it. Recommended: ceiling 8192, large-prompt cap 8192, and raise
`LLAMA_PROXY_QUEUE_WAIT_SECONDS` accordingly (see PLAN). Clients should still
chunk large writes (see Finding 7).

## Finding 2 - RAM critical errors - ROOT CAUSE FOUND

Engine binary string + journal confirm: RAM guard default `--ram-reserve-mib 2048`,
hard floor 1024 MiB. Journal Dec 7 05:26: `RAM critical (981 MiB free < 1024 MiB
hard floor): request stopped; other programs took 2218 MiB since the engine was
ready`, plus chronic `RAM low: ~2000 MiB free < 2048 MiB guard` warnings.

Current memory: 31 GiB total, ~28 GiB used, MemAvailable 2.4-3.8 GiB, swap 17 GiB
used. Basalt cgroup: 22.9G RAM (peak 24.3G) + 10.6G swap (peak 11.5G). Engine
RSS 20.5 GiB, VmSwap 9.4 GiB. At load it placed cuda0=13.3GiB ram=6.3GiB, but it
has since grown ~14 GiB (adaptive expert swaps, checkpoint pool default 4096 MiB,
conversation parking). NOTE: Dec 7 test configs on this same machine used
`expert-cache=5600 resident-budget=9.5GiB checkpoint-pool=512MiB` (cuda0=11.5GiB
ram=8.1GiB, the setup in HF discussion 93 for identical hardware); production
dropped those caps. Other services are small by RSS (dockerd, runners, node
dev servers) - the pressure is mostly Basalt's own unbounded growth + swap.

## Finding 3 - engram / n-gram (PLE) table: already on SSD in Basalt

The Basalt pack's n-gram table is IQ4_NL inside the 33G `.basalt` file
(docs/models/qwen4-35b-a3b.md, 0.7.1: "most of the file", ~11.5 GB class).
Engine flag `--ple-io` defaults to `direct` = 4 KiB reads from SSD, table
takes NO RAM; `ram` locks it in RAM. Production command line does not set
ple-io, so `direct` is already in effect. Make it explicit in config
(`"ple-io": "direct"`) so it cannot drift; optionally tune
`ple-row-cache` (default 1,048,576 rows x 90B = ~94 MiB) / `ple-inflight`.

Do not confuse with `~/Models/qwen4/engram-test/` (llama.cpp stack, DISABLED):
40G BF16 engram GGUF file + UD-IQ3_XXS GGUFs + `--cpu-moe --moe-cache-mib 7168
-ot per_layer_token_embd=CPU`. That stack puts the engram table on CPU/RAM by
design (`--ot` CPU override) - that is the RAM cost the note refers to. It is
not the running service. If the GGUF/engram path is wanted again, it needs its
own RAM budget decision (PLAN phase 5); it is not needed for Basalt.

## Finding 4 - sampling defaults

Live defaults come from the model file (Qwen generation_config: temp 1.0,
top_p 0.95, top_k 20), overridden today only by config `temperature: 0.2`.
Config entry keys `temperature/top-p/top-k/min-p/seed` are supported
(0.7.2 docs/configuration/index.md) and override model-file defaults;
request fields still win. Nothing sets presence/frequency penalties
(engine default 0) - keep it that way for coding (Pi-Agent ablation:
presence-penalty 1.5 cost -15..-20% multi-file pass rate).

## Finding 5 - chat template: NOT applicable to Basalt

Basalt Qwen4 renders with its own encoder (`serve/models/qwen4_encoding.py`),
`/props` confirms. The orangepurple/Qwen4-chat-template Jinja file
(already on disk: `~/Models/qwen4/engram-test/templates/Qwen4-chat-template-custom_v2.jinja`)
only applies to the llama.cpp/Jinja path. There is no Basalt config key to
swap the encoder template. Treat template work as llama.cpp-stack only.

## Finding 6 - LoRAs: AntiSlop Basalt claim UNVERIFIED, Pi-Agent is llama.cpp-only

- AntiSlop card (Sypher760) says Basalt 0.7.1+: `"lora": "....gguf:1.0"`.
  BUT: no `lora` in 0.7.1 or staged 0.7.2 `serve/config.py`, docs, or engine
  `--help` (checked both). Stock Basalt will likely refuse the unknown key.
  The card's eval itself was on Basalt 0.7.1, so the author likely used a
  fork/build with LoRA support. v2 file downloaded+verified (26.3 MiB,
  shared_expert only, scale 1.0, DFlash acceptance unchanged on their setup).
- Pi-Agent card (jamesarslan) gives llama.cpp usage only (`--lora ... --temp 0.6
  --presence-penalty 0.0 --reasoning-budget 3072`); no Basalt instructions.
  v4 file downloaded+verified (108 MB F16, 310 tensors). Eval: temp 0.0 for
  graders, 0.6 live Pi 1.8.0. Higher risk on Basalt: touches attention/GDN.
- Machine already had older GGUFs (AntiSlop 32M likely v1, Pi-Agent-v2 85M)
  under engram-test/adapters/ for the llama.cpp stack.

## Finding 7 - PUT line-range write errors: client-side, not server

`PUT 20.=29: rejected: body restates line 19...` is the coding client's
line-edit validator rejecting a range/body mismatch. No server config causes
or fixes it. Mitigations: (a) raise output ceiling (Finding 1) so chunked
writes fit in one turn; (b) client/prompt guidance to emit exact ranges and
split large writes - already the harness instruction. Nothing to change in
Basalt/proxy; note it in PLAN so nobody hunts for a server flag.

## Finding 8 - Basalt latest release

Installed 0.7.1 (2026-12-06). Latest is v0.7.2 (2026-12-09) from
jesdga95/basalt. Relevant: +30% decode at 800K ctx (cluster top-k; +16% @200K),
lone-request experts-in-RAM decode +8-18% (#1248 fix - this machine's case),
conversations to disk without stopping slots, `--max-running` now defaults 1
(already explicit here), config stays v2, NVFP4 pack unchanged. The "+30%"
claim is at 500-800K context, not 128K - expect smaller gains here, measure.

HF discussion 93 (Qwen/Qwen4-35B-A3B) is a same-hardware report (5060 Ti 16GB
+ 32GB RAM): `--kv nvfp4 --expert-cache 5600 --resident-budget-gib 9.5
--checkpoint-pool-mib 512 --vram-reserve-mib 900 --max-running 1`, 100-155 t/s,
0 SSD expert reads. Useful as the RAM-budget reference; its decode is slower
than current prod (260-350 t/s), so adopt caps via A/B, not blind copy.

## Staged (done during audit, service untouched)

- `~/basalt-update-2026-12-10/downloads/basalt-v0.7.2-linux-x64.tar.gz`
  sha256 2fea0afd...04d verified vs GitHub release digest.
- Extracted to `~/.local/share/basalt/0.7.2/basalt-v0.7.2-linux-x64/`,
  `bin/basalt --version` = v0.7.2. NOT wired into the unit.
- AntiSlop v2 + Pi-Agent v4 GGUFs in downloads/ (sha256 in PLAN).
- After staging: basalt-qwen4 + llama-proxy still `active`, /props unchanged.

## Preflight validation (2026-12-10, before any stop)

- Backup snapshot: `~/basalt-update-2026-12-10/backups/20261210-013957/`
  (config, totals, both units, full `systemctl cat`, /props, /status, free, GPU).
- 0.7.2 tree got a `.venv` (python3.12 + pinned requirements.txt, deps import OK),
  matching the 0.7.1 install method. Without it the launcher falls back to
  system python3.14 - avoid.
- Proposed config (`config/qwen4-v072-proposed.json`) validated three ways:
  1. Mock engine on :18099 with the 0.7.2 server: /props shows
     temp 0.3, top_p 0.95, min_p 0.01, top_k 64, presence_penalty 0.0, seed 42.
  2. `serve.config.load_config_file` (0.7.2 code): parses; argv/shared/own
     engine words exactly as intended (ple-io direct, resident-budget-gib 9.5,
     checkpoint-pool-mib 512, ram-reserve-mib 2048, spec 6, kv int8...).
  3. `check_engine_flags` against `bin/basalt --list-flags` (149 flags): OK.
- LoRA test, same path: `"lora": "...:1.0"` becomes engine word `--lora`,
  then REJECTED: `models[0]: --lora is not an engine flag`. Stock 0.7.2
  cannot apply AntiSlop (or Pi-Agent) on Basalt. Confirmed, not assumed.
- Scripts 10/20/30 dry-run clean (queue check, JSON validity, version print).

## Incident during preflight (disclosed)

At 01:40 CST a `pkill -f serve.server` used to clean up a mock-engine test
also matched the production wrapper (`-m serve.server`), stopping
basalt-qwen4 at 01:40:13 (one in-flight request ended `error`, queued
clients saw a gap). It was restarted immediately on the unchanged 0.7.1
config; by 01:40:50 it had reloaded (cuda0=13.3GiB ram=6.3GiB, same as
before) and /props was identical. No config was changed by the incident.
Lesson recorded in scripts: never pattern-kill `serve.server`; mock tests
must kill by PID. The planned upgrade restart must still be scheduled for
an empty queue (proxy waiting=0), by systemd, not by signal patterns.
