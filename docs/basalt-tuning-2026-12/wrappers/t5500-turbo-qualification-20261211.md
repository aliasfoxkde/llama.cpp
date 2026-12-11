# t5500-burst (T5500 frontdoor Turbo) lane qualification — smoke tested, 2026-12-11

Lane: `t5500-burst`, `http://192.168.0.203:8082/v1` (T5500 frontdoor aggregating
`t5500-turbo-gpu0`/`gpu1`, Qwen4-35B-A3B UD-IQ2_XXS, 8×96K slots, Q4_0 K/V)
on the T5500 host (dual Tesla V100-SXM2-16GB, enp6s0 14:fe:b5:f1:30:cf).
Declared on the `Turbo` model entry (alias `amortyx-agent`):
`tool_loop_qualification: smoke_tested`,
`code_change_qualification: smoke_tested`,
`task_list_qualification: smoke_tested`.

## Evidence (live runs, 2026-12-11 ~09:40 UTC, direct to frontdoor)

1. Chat: model `Turbo` answered (first request on the unit was slow and
   thinking consumed a 64-token cap, content empty; subsequent calls warm).
2. Tool loop turn 1 (forced `tool_choice=get_weather`): `finish=tool_calls`,
   arguments `{"city":"Paris"}` valid JSON, 11.3 s.
3. Tool loop turn 2 (tool result supplied): final answer
   "It is currently 21°C with clear skies in Paris.", stop, 9.1 s.

Frontdoor metadata: Turbo served+loaded, per-sequence context 98304,
aggregate 786432 over 8 slots, mmproj vision configured; aggregate_tps
184.51 measured by the frontdoor profile catalog. Ultra (Qwen3.8-27B
GSQ-RCO) exists on the same frontdoor, loadable, not served.

## Role in the fleet

Burst/overflow lane behind `fedora-local` in chain order (entries order).
Not yet exercised for overflow under load, and WoL cold-start is not wired
(host currently powered with both replicas running). Qualifications above
cover the narrow live tool loop only — smoke tested, not production
qualified. Full context: basalt-tuning backup in aliasfoxkde/llama.cpp
branch `basalt-tuning-2026-12` (RESULTS-2026-12-11.md Addendum 5).
