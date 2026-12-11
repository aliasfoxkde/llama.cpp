# fedora-pro (Basalt Turbo) lane qualification — smoke tested, 2026-12-11

Lane: `fedora-pro`, `http://192.168.1.202:8082/v1` (llama-proxy → Basalt 0.7.3,
Qwen4-35B-A3B NVFP4, MR4, ctx 131072) on the Fedora host (RTX 5060 Ti 16GB).
Declared on the `Turbo` model entry (alias `amortyx-agent`):
`tool_loop_qualification: smoke_tested`,
`code_change_qualification: smoke_tested`,
`task_list_qualification: smoke_tested`.

## Evidence (live runs, 2026-12-11 ~09:00 UTC)

1. Direct upstream tool loop via the proxy (model `Turbo`, forced
   `tool_choice=get_weather`):
   - turn 1: `finish_reason=tool_calls`, arguments `{"city": "Paris"}` valid JSON
     (44 completion tokens, 17 reasoning).
   - turn 2 (tool result supplied): final answer "21°C with clear skies", stop.
2. Via the fleet router (`amortyx-router-claude-live`, model `amortyx-agent`):
   forced tool call returned `finish=tool_calls` with valid JSON arguments.
   Before this qualification the same request correctly failed closed with
   `503 no_qualified_lane` (no provider declared tool-loop qualification).
3. Claude Code through `claude-amortyx`: routing-table gates pass
   (`qualified_candidates.code_change_with_tools: [fedora-pro]`,
   safe_input_tokens 111000 after 20k reserve); agent created `hello.txt`
   with exact content via its write tool.
4. omp (oh-my-pi) through `omp-amortyx` (Anthropic-messages shape):
   smoke reply ok; agent created `hello.txt` with exact content via tools.

## Geometry measured for the lane declaration

- Context: 131072 (Basalt config), 4 slots (concurrency_limit 4 declared).
- Prefill: 6824–7369 tok/s fresh-restart at 14k/28k/57k tokens
  (long2 varied-text probes); declared rate 6000 tok/s in
  `providers.prefill_tokens_per_second` (at/above measured first-output
  times at every probed size).
- `max_input_tokens: 131072`, `max_output_tokens: 16384`.

## Known limits of this evidence

- Smoke-tested, not production-qualified: one bounded tool loop + code-change
  tasks per client, not repeated held-out workloads.
- Cold-slot first generations on Basalt took 16–88 s (graph capture /
  expert-placement warmup per slot after engine restart); slot warmup after
  restarts is an operational requirement, and the stream-establishment
  window (AMORTYX_FEDORA_STREAM_PROBE_BASE_TIMEOUT_MS=120000) bounds
  tool-held streams whose generation must complete inside it.
- Full sweep data: basalt-tuning backup, commit history in
  aliasfoxkde/llama.cpp branch `basalt-tuning-2026-12`
  (docs/basalt-tuning-2026-12/RESULTS-2026-12-11.md).
