# Fedora Qwen4 configuration and harness qualification plan

**Status:** Proposed only. No benchmark, model change, service restart, or configuration change has been performed for this plan.

**Updated:** 2026-12-20 (Basalt option/version audit)

## Purpose

Find the best Qwen4 setup for intelligence per unit time, with aggregate
throughput as the primary performance goal. The comparison must show whether
model packs, reasoning settings, adapters, the engram table, or the Amortyx /
Backend-Fixed harness change task success, tool capability, token use, or
latency. Keep quality and speed visible as separate measures so a faster but
less capable setup cannot appear to win by tokens per second alone.

This is a test plan, not authorization to run the tests or alter the live
service.

## Last observed control to preserve

The read-only Fedora audit on 2026-12-15 found:

| Item | Current control |
|---|---|
| Client route | Fedora API proxy `:8082`, model ID `Turbo` |
| Backend | Basalt 0.7.3, `basalt-qwen4.service` |
| Active model | `$HOME/Models/swift-qwen4/Swift-Qwen4-35B-A3B-NVFP4.basalt` |
| Official Basalt comparison pack | `$HOME/Models/basalt-qwen4/Qwen4-35B-A3B-NVFP4.basalt` |
| Context and concurrency | 131,072 tokens per sequence, 8 slots |
| KV and vision | int8 KV, dynamic vision; use text-only for the primary matrix |
| Drafting | DFlash2, spec 9 |
| Sampling | temperature 0.2, top-p 0.95, top-k 20, min-p 0, seed 42 |
| Reasoning | high effort, 8,192-token budget, 256-token thinking-loop guard, automatic answer room |
| Config | `$HOME/.config/basalt/qwen4-v071-optimized.json` |

Capture fresh copies and hashes immediately before any future test. The live
service may change after this plan was written. The official and Swift packs
are separate artifacts even though both are named for Qwen4-35B-A3B NVFP4.
Record their source revisions, pack metadata, tokenizer/template contents,
file hashes, and any conversion or patch history before attributing a result
to one specific difference.

The observation is now stale until rechecked. On 2026-12-20, this workspace
could not reach Fedora by SSH or its API proxy on port `8082`; no current
service version, model ID, configuration, or queue state was verified. Do not
start a benchmark from the values above without a fresh, read-only preflight.
The Basalt 0.7.3 values below describe the recorded baseline, not a claim about
what is running now.

The historical local notes `docs/basalt-qwen4-update-2026-12-10/AUDIT.md` and
`docs/basalt-qwen4-update-2026-12-10/BENCH.md` describe Basalt 0.7.1/0.7.2 and
earlier concurrency settings. They remain local-only evidence and are not
included with this public plan. Do not use their measurements as a 0.7.3
baseline.

## Review findings and work queue

This review found design gaps, not demonstrated runtime defects. The first
three items block interpretable results; later experiments depend on them.

| ID | Priority | Finding and impact | Acceptance condition |
|---|---|---|---|
| FQ-01 | P1 | The hard task set, task counts, and score rules are not yet frozen. Without these, a score can be tuned to the questions or weight the easiest category too heavily. | Versioned development set and sealed holdout; task and category counts, grading, and weights declared before comparing candidates. |
| FQ-02 | P1 | The harness comparison can confound Backend-Fixed effects with Amortyx routing, cache hits, or a different served model. | Pin Amortyx to Fedora `Turbo` and bypass exact cache, or label the result as a whole-router comparison and report the actual provider for every call. |
| FQ-03 | P1 | The plan names token and latency metrics but lacks a collection contract. Basalt's OpenAI API exposes prompt, completion, cached-prompt, and reasoning-token usage; TTFT must be timed by the streaming client. | One request record joins client timings, server usage, task grade, and effective model/config; missing fields are marked unavailable, never guessed. |
| FQ-04 | P2 | The requested matrix spans different runtimes and has a large interaction space. A full factorial campaign would consume time and make attribution harder. | Use a screening funnel; run interactions only for settings that pass their single-factor gate. Keep Basalt, llama.cpp, and harness scorecards distinct. |
| FQ-05 | P2 | Chat-template off is not a supported Basalt Qwen4 arm, and the installed Basalt 0.7.3 config option registry has no LoRA key. Treating either as a normal Basalt toggle risks testing an ignored or invalid setting. | Verify effective state first; mark unsupported axes as blocked or move them to a separately labelled compatible runtime. |
| FQ-06 | P1 | The suggested `--reasoning-budget-message` belongs to llama.cpp's server. It is not a Basalt 0.7.3 option, and injecting prose at the budget boundary would not enforce a tool call. | Do not add it to the Basalt config or request. Keep the explicit Basalt budget arm; test the llama.cpp option only in the separate GGUF runtime campaign and label it as a message intervention. |
| FQ-07 | P1 | The recorded Basalt 0.7.3 baseline predates releases 0.8.0 and 0.9.0, so current features and runtime behavior may differ. SSH and proxy access failed from the audit workspace on 2026-12-20. | Restore read-only access and recapture live version/config before any run. Treat an engine upgrade as its own compatibility and performance arm; never mix it into the pack/config A/B. |

## Recommended execution order

1. **Freeze the observation boundary.** Re-read the live proxy/backend config,
   model identity, queue settings, and current usage telemetry. Record a fresh
   baseline without changing the service. Name the exact direct and routed
   endpoints used by each campaign. From existing logs, capture a
   content-free request profile: prompt/output length bands, tool presence,
   arrival rate, active slots, queue delay, client/API shape, and error rate.
   Use this to set the target workload mix and concurrency before scoring.
2. **Prove measurement collection.** Send one short and one streamed request
   through the direct backend and the public proxy during an approved idle
   window. Join client TTFT/latency, server token usage, actual served model,
   and proxy queue time. Confirm repeated requests cannot be served from a
   cache across arms. Stop here if model identity or usage cannot be verified.
3. **Build and calibrate the evaluation set.** Draft development tasks, run
   only the current control on that set, repair ambiguous/flaky grading, and
   tune task difficulty there. Keep the sealed holdout unopened during task
   design and configuration tuning. Start with 6-8 tasks per category for the
   pilot; expand categories with wide uncertainty toward at least 20 tasks
   before making a broad quality claim.
4. **Screen the model packs.** Compare official Basalt NVFP4 and Swift under
   identical Basalt settings on the pilot, then evaluate both finalists on the
   full development set. Advance only candidates with no critical regressions
   and a measurable quality or throughput gain.
5. **Tune reasoning and capacity.** Sweep budget first, effort separately,
   then concurrency for the winning pack. Use short representative batches to
   screen. Run the full hard suite only on the current control and the best
   one or two candidates.
6. **Test the harness.** Run matched-request replay, then the four full-task
   arms. If Amortyx cannot be pinned to this Fedora model or cache bypassed,
   report system-level capability and latency only; do not attribute the
   difference to Backend-Fixed or the model.
7. **Run conditional branches.** Investigate Basalt LoRA support only if its
   current build actually exposes it. Keep alternate templates, the
   Q8_0/BF16 engram comparison, and llama.cpp reasoning-budget message tests
   in their own llama.cpp campaign.
8. **Confirm and publish.** Re-run the control and leading candidates on the
   sealed holdout, with randomized order, paired task seeds, raw records, and
   confidence intervals. Write a promotion proposal only after this gate.

Do not run every cross-product. The initial campaign should have only three
primary questions: official pack vs Swift, reasoning budget/effort, and
aggregate capacity. Template, LoRA, harness, and engram work are gated branches
with separate scorecards.

## Capability gates and interpretation

Resolve support before scheduling model runs. A rejected or silently ignored
setting is not a valid experimental arm.

| Requested comparison | Current evidence | Plan |
|---|---|---|
| Official Basalt NVFP4 vs Swift NVFP4 | Both pack files exist locally; the Swift pack is active. | Primary same-runtime model-pack comparison after metadata/hash audit. |
| Chat template on/off | Basalt selects its model-specific Qwen4 encoder; the documented Qwen4 path has no on/off switch. | Do not claim a Basalt template A/B. Test template variants only in a separate runtime that supports them, with its own control, or compare renderings as a diagnostic. Keep runtime changes out of the model-pack result. |
| LoRA on/off | Basalt 0.7.2 rejected `--lora`; the installed 0.7.3 config option registry also has no LoRA key. | Keep the Basalt LoRA arm blocked. Revisit only if a later build documents support and exposes effective loaded-adapter state; otherwise test adapters on a separately reported compatible runtime. |
| Other adapters | Local notes identify AntiSlop v2 and Pi-Agent v4 as candidates, with different tensor coverage and risk. | Inventory provenance, base-model compatibility, license, hashes, tensor targets, rank/scale and intended use. Test one adapter at a time; stack adapters only after independent wins and an explicit interaction test. |
| Q8_0 vs BF16 engram table | Basalt's NVFP4 pack carries its own PLE/ngram table. The separate local BF16 engram file belongs to the llama.cpp GGUF experiment. | Treat this as a distinct llama.cpp track. Hold the same GGUF, runtime, and all other settings fixed; change only the engram tensor format. Do not present it as a Basalt setting comparison. |
| Amortyx / Backend-Fixed on/off | This compares the surrounding harness as well as model calls. | Use separate matched-request and full-task experiments. Capture every prompt, tool, routing, and retry change introduced by each layer. |
| `--reasoning-budget-message` | llama.cpp documents this as text inserted before the end-of-thinking marker when its reasoning budget is exhausted. Basalt 0.7.3 documents no such option. | Do not pass it to Basalt. In llama.cpp, test it only as a separate answer-quality intervention; it adds text and may affect the continuation but does not guarantee a tool call. |
| Budget close style | Basalt 0.7.3 has `reasoning-budget-tokens` and `answer-room`; its configuration reference has no `reasoning-wrap-up` option. Basalt 0.9 documents `reasoning-wrap-up: model|bare`. | Keep close behavior constant in the recorded 0.7.3 baseline. If the live engine is upgraded, establish a new baseline, then test the 0.9 close style separately. |

Basalt's `force-call-on-reopen` is a server setting for tool-offered requests:
when the model reopens a thinking block before speaking or calling a tool, it
closes the block and requires a tool call. It is not a general empty-block
filter and does not close every empty block. Keep it fixed for the main model
comparison; run a small, separately labelled on/off ablation only if traces
show that specific failure pattern. Basalt 0.7.3 documents the option as off
by default. Do not use it to infer a general intelligence gain.

## Evaluation set: difficult enough to expose deltas

The current 52-task arithmetic/code probe remains a regression check, not the
primary intelligence score. Build a versioned suite with development tasks
and a sealed holdout. Calibrate difficulty using only the current control on
the development set. Never use holdout outcomes to edit tasks or tune a
candidate. Aim for roughly 35% to 75% control success per major category on
the development set, and revise tasks that are trivial, ambiguous, flaky, or
impossible. Freeze tasks, graders, tool schemas, starting state, and time/token
limits before comparing arms.

Include these categories:

| Category | Example challenge | Preferred grading |
|---|---|---|
| Repository engineering | Multi-file bug fixes, unfamiliar code, regressions, conflicting tests, root-cause analysis, and changes where the obvious patch is wrong. | Hidden tests, exact invariants, expected diff constraints, and independent review for subjective quality. |
| Terminal and environment use | Diagnose a failing build or service, inspect unfamiliar artifacts, recover from a failed command, and produce a verified result under a time budget. | State assertions, command outcomes, artifact hashes, and task-specific checks. |
| Tool use | Choose between similar tools, make dependent calls, handle malformed or stale results, recover from a tool error, and stop when evidence is sufficient. | Tool selection, schema validity, argument correctness, completion state, unnecessary calls, and side effects. |
| Long-context reasoning | Resolve facts spread across files, find a small exception among distractors, and reconcile contradictory sources with recency/authority rules. | Exact citations to evidence and correct conclusion; include unseen held-out documents. |
| Planning and execution | Decompose a task with constraints, perform the work, validate it, and report only verified results. | End-state checks plus required validation evidence. |
| Quantitative and logic | Multi-step problems with plausible shortcuts, hidden assumptions, unit conversions, boundary cases, and counterexamples. | Exact answer or executable verifier, with intermediate constraints where useful. |
| Harness-specific workflows | Use memory, repository instructions, routing, skills, and tool policy to complete a realistic task. | Successful end state, correct use of available capability, time/tokens, and policy/format compliance. |
| Vision (separate track) | Inspect diagrams, screenshots, or documents only if vision is part of the intended production route. | Structured extraction and task outcome; record image path/size and vision encoder settings. |

Use some public task sources for comparability, but do not let them dominate
the score. Terminal-Bench is explicitly designed around difficult terminal
work and provides task environments and verifiers; select a manageable,
relevant subset and pin its version. SWE-bench Verified can supply real issue
tasks, but its public solutions may be present in model training, so treat it
as a reference score rather than a contamination-resistant holdout. Add fresh
private tasks derived from real Fedora/Backend-Fixed work, with sanitized
repositories, hidden tests, and no answer key in the prompt. See
[Terminal-Bench](https://github.com/harbor-framework/terminal-bench),
[SWE-bench Verified](https://www.swebench.com/verified), and OpenAI's note on
[SWE-bench Verified contamination](https://openai.com/index/why-we-no-longer-evaluate-swe-bench-verified/).

Do not use another model as the sole grader. Prefer deterministic checks. For
subjective answers, blind the reviewer to the model/config and use a rubric
with at least two human ratings on a sample. Preserve all raw answers and
grader outputs.

## Test sequence

### Phase 0: preflight and reproducibility

- Confirm a maintenance window, zero production queue, rollback snapshot, disk
  space, thermals, and an idle GPU. Never run the capacity sweep while serving
  ordinary users.
- Record system load, Basalt and proxy versions, binary hashes, service
  commands, config, environment, model and adapter hashes, pack metadata,
  context, KV, slots, draft settings, and benchmark commit.
- Verify that each proposed option is accepted and reflected in effective
  runtime state. Check that each adapter is actually loaded, not merely named
  in a request/config.
- Pin the exact input token count, output cap, tools, sampling, reasoning
  budget, timeout, initial repository/container state, and expected result for
  every case.
- Capture a clean baseline run through both the direct backend and the public
  proxy. Record any request transformation or proxy cap.

### Phase 1: official pack vs Swift pack

Use the same Basalt 0.7.3 binary, config, reasoning controls, DFlash2 settings,
context, slot count, sampling, prompt set, and serving path. Change only the
model pack. Run text-only first to avoid vision being an extra factor. Run
separate matched A/B pairs in randomized order. Separate cold model-load,
warm inference, no-prefix-reuse, and production-like session-continuation
measurements. Use fresh session IDs for independent tasks and record prefix
reuse for continuation tests. Then repeat the winner with the production
vision path as its own track.

Report both absolute results and paired deltas. If tokenizer, encoder, or
embedded PLE differs, identify that as part of the pack change; it cannot be
attributed to weights alone.

### Phase 2: reasoning budget and effort

Keep the pack fixed. Test the current high / 8,192 setting against a small
budget ladder such as 2,048, 4,096, 8,192, and 16,384. Separately compare
supported effort levels while holding the budget fixed. Do not sweep effort
and budget together. Include tasks where short reasoning is enough and tasks
where more deliberation is likely to matter. Record budget exhaustion,
thinking-loop guard activations, answer-room use, incomplete answers, and
answer tokens after thinking ends. Leave `force-call-on-reopen` fixed for this
sweep. If the baseline traces show the model reopening a thinking block before
acting on offered tools, add a small, separate on/off tool-use ablation; if
that pattern is absent, skip it.

Use Basalt's `reasoning-budget-tokens` setting or the corresponding API field
for this Basalt campaign. Do not pass llama.cpp's `--reasoning-budget-message`
to Basalt. The suggested message, `Thinking budget reached. Proceed with the
best action or response now.`, is only a natural-language nudge in a runtime
that supports it; it does not guarantee a tool call and can change output and
token use. Keep it out of the primary matrix. Basalt 0.9's
`reasoning-wrap-up` option is a separate engine-version/configuration test,
not a drop-in substitute for that message.

### Phase 3: concurrency and aggregate throughput

Use a fixed workload mix with short, typical, and long requests. Sweep 1, 2,
4, 6, and 8 simultaneous clients, respecting the live profile's limits. Use
the same request arrival schedule for each candidate. Include one realistic
mixed-length queue test after isolated concurrency runs.

The primary throughput view is successful weighted task points per hour at
each concurrency level. Define an open-loop offered arrival schedule from the
captured request profile, so queueing and missed deadlines remain visible;
also run a closed-loop saturation sweep to find maximum capacity. Report
generated tokens/second and completed requests/second, but do not treat either
as quality. Count timeouts, 429/503 responses, and retries in the offered load
and completion denominator. Find the throughput plateau and the point where
added concurrency worsens queue delay or task completion. Keep single-request
responsiveness as a secondary result.

### Phase 4: template and LoRA branches

First complete the Phase 0 capability checks. Basalt has no documented
Qwen4-template off switch; do not mutate the production pack or pretend that
raw prompt text is equivalent to the Qwen4 encoder. If a separate backend
supports an alternate template, compare its native template and a reviewed
alternative only with the same model artifact and a clearly labelled
cross-runtime control.

For each supported LoRA, compare no adapter, adapter at the documented default
scale, and optionally one conservative lower scale. Do not combine adapters
in the first pass. AntiSlop and Pi-Agent must be evaluated against the exact
base pack they target; reject incompatible tensor mappings. Include tool
calling, code edits, prose quality, refusal/hallucination checks, and
speculative acceptance. If a LoRA requires llama.cpp, report it in the
llama.cpp track rather than as a Basalt result.

### Phase 5: harness contribution

Run two related experiments because a harness can improve end-to-end
capability without changing the model's raw answer quality.

1. **Matched-request replay:** send the same serialized request, tool schema,
   and model parameters directly to Basalt and through each stack layer. Use
   logs to identify added system text, tool definitions, retrieved memory,
   routing, truncation, retries, and token-count differences. Add a fresh
   nonce or disable exact-response caching. Pin Amortyx to the Fedora `Turbo`
   provider if possible; if it fans out or selects another model, record the
   actual provider on every request and treat those results as a router
   campaign, not a model comparison.
2. **Full-task ablation:** use the same agent/client, task, repository state,
   tools, budget, and model pack in a 2x2 design: Backend-Fixed off / Amortyx
   off; Backend-Fixed on / Amortyx off; Backend-Fixed off / Amortyx on; and
   both on. If a layer cannot be disabled or independently pinned, record
   that limit and avoid claiming a causal effect for it.

Give each arm a fresh home, conversation, memory namespace, and workspace so
one arm cannot inherit another's instructions, cache, or previous progress.
Version the exact Backend-Fixed policies and skills in the on arm. Grade task
completion and capability as well as raw model output. Capture which tools,
memory, policies, and routing decisions were available and used. This will
test the observed real-world impression that the full stack makes the local
model act more capable, while separating gains from prompt context, retrieval,
tool access, and orchestration.

### Phase 6: engram table precision (separate llama.cpp study)

The Basalt NVFP4 pack contains its own PLE/ngram table and does not expose the
local GGUF engram tensor as a BF16/Q8_0 switch. Use the separate llama.cpp
Qwen4 GGUF setup documented in the local-only December audit notes.
Pin the same target weights, tokenizer, template, runtime build, context,
offload, sampling, and draft configuration; vary only the table representation
between Q8_0 and BF16. Confirm the effective tensor type from startup logs or
model inspection before accepting a run. Compare quality and memory/latency
changes, then report this as a distinct runtime experiment, not as a Basalt
NVFP4 result.

### Phase 7: confirmation

Re-run the leading configuration and the current control on the sealed holdout
with randomized order. Repeat the harness comparison for the leading model
settings. Only after the score is stable should a separate promotion proposal
be written.

## Run counts and controls

- Performance microbench: 3 warm-ups, then at least 5 paired rounds per arm;
  increase to 10 if the paired spread overlaps the claimed gain.
- Quality suite: at least 3 independent runs per task/config for stochastic
  tasks, using fixed and recorded seeds where supported. Use 5 for tasks with
  high run-to-run variance. Publish pass@1 and pass@k separately.
- Interleave A/B order to reduce temperature, cache, and background-load bias.
- Use the same sampled prompts and arrival schedule for each paired run.
- Keep a sealed final set untouched during config tuning. Version the dev set
  and holdout separately.
- Report confidence intervals for pass-rate and paired latency/throughput
  deltas. Investigate every critical regression, not only aggregate score.

## Required measurements

### Per request and per task

- End-to-end wall time, queue wait, time to first token (TTFT), prefill time,
  decode time, total response latency, and tool round-trip time.
- Prompt tokens, cached prompt tokens, generated reasoning tokens, answer
  tokens, tool-call tokens, total tokens, and finish reason. Use Basalt's
  reported `reasoning_tokens` and cached-token usage fields where the selected
  API shape returns them. Record them as unavailable when absent; do not
  estimate hidden reasoning from visible text.
- Correctness score, pass/fail, severity, retries, tool calls, invalid tool
  calls, repeated/no-op calls, answer completeness, and task completion state.
- Tokens and seconds per successful task, plus token savings relative to the
  paired control. Do not call fewer tokens a saving when success regresses.

### Per run and system

- Aggregate output tokens/second, requests/second, successful task points/hour,
  per-client latency and throughput, and p50/p95 queue and completion delay.
- Basalt slot occupancy, prompt/decode rates, draft acceptance, expert/PLE hit
  statistics where exposed, cache state, request errors, and restarts.
- VRAM, GPU utilization/power/temperature, CPU load, RAM available, swap,
  storage throughput, and any thermal or memory-pressure events.
- Wall-clock duration for the whole run, model load/reload time, failure and
  recovery time, and total GPU-active time.

Store raw JSONL per request, benchmark outputs, exact prompts/tools, logs,
system telemetry, config snapshots, and artifact hashes together. Keep private
or sensitive task content in a restricted run store; publish a scrubbed
summary and manifest. A summary table without raw artifacts is not a
qualified result. Report the warm-service throughput window separately from
model load/reload wall time; include queue wait, tool time, retries, and
failures in end-to-end task time.

## Decision rule

Choose from the quality/aggregate-throughput Pareto frontier. Unless a
production workload mix is measured and frozen first, weight task categories
equally and tasks equally within each category. The primary performance
ranking is macro-averaged passed task points per wall-clock hour at the target
concurrency mix. Report overall and per-category pass rates separately, plus
maximum aggregate generated tokens/second and single-request latency. A
candidate cannot win if it causes a critical tool, code, or safety failure,
even if its aggregate token rate increases. Use paired bootstrap intervals
over tasks/seeds for quality and paired runs for latency/throughput; publish
all exploratory comparisons as such. Require at least a 5% paired improvement
beyond measured run noise for a speed claim. Keep the current configuration
if results are inconclusive.

## Current limitations to resolve before scheduling

- Confirm the official and Swift pack revisions and any differences in
  tokenizer, encoder, engram/PLE, and auxiliary files.
- Basalt 0.7.3's installed config option registry has no LoRA key. Keep the
  Basalt adapter arm blocked unless a later build documents support and exposes
  effective loaded-adapter state in logs or status.
- Identify supported Backend-Fixed and Amortyx toggles and capture their
  request transformations.
- Decide which public benchmark subsets and licenses are acceptable, then
  create and freeze the private hard-task holdout.
- Decide whether the BF16 engram comparison will use the existing llama.cpp
  stack and how to verify the table tensor's effective type.

## Research sources

- [Basalt 0.7.3 configuration reference](https://github.com/jesdga95/basalt/blob/v0.7.3/docs/configuration/index.md)
- [Basalt 0.9 configuration reference](https://github.com/jesdga95/basalt/blob/v0.9.0/docs/configuration/index.md)
- [llama.cpp server reasoning-budget options](https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md)
- [Basalt releases](https://github.com/jesdga95/basalt/releases)
- [Basalt Qwen4-35B-A3B model guide](https://github.com/jesdga95/basalt/blob/main/docs/models/qwen4-35b-a3b.md)
- [Basalt model index](https://github.com/jesdga95/basalt/blob/main/docs/models/index.md)
- [Basalt 0.7.3 changelog](https://github.com/jesdga95/basalt/blob/main/docs/changelog/0.7.3.md)
- [Terminal-Bench repository](https://github.com/harbor-framework/terminal-bench)
- [SWE-bench Verified](https://www.swebench.com/verified)
- [OpenAI: why we no longer evaluate SWE-bench Verified](https://openai.com/index/why-we-no-longer-evaluate-swe-bench-verified/)
- Local-only evidence: `docs/basalt-qwen4-update-2026-12-10/AUDIT.md` and
  `docs/basalt-qwen4-update-2026-12-10/BENCH.md`. These files are not part of
  this public plan commit. See the tracked
  [model qualification plan](LOCAL-MODEL-QUALIFICATION-PLAN.md) for broader
  multi-profile planning.
