# T5500 Burst Compute Roadmap

**Updated:** 2026-11-28
**Current posture:** T5500 is reachable and the GPUs are usable for supervised work. Its old LLM unit is disabled. Automatic power control remains disabled until the fan telemetry issue is repaired/cleared and a cold-boot WoL path is proven.

This roadmap is a dated work ledger for turning the T5500 into an optional burst worker managed by the always-on Debian miniPC. It covers inference first, then other queued GPU/CPU jobs. See the [audit and benchmark report](T5500-BURST-COMPUTE-AUDIT-2026-11-27.md) for measured profiles and raw data.

## State and decisions

| Item | State | Evidence / next action |
|---|---|---|
| T5500 access | Done | SSH alias `t5500` works; host is Dell Precision T5500 at 192.168.0.203, also on 192.168.1.x. |
| Old LLM process | Contained | `t5500-llama.service` is disabled and inactive. Leave it disabled; the four route profiles use separate user units and per-GPU locks. |
| GPU inventory | Done | Two Tesla V100-SXM2-16GB, CUDA compute 7.0; inference measured on llama.cpp and Strata. |
| WoL capability | Confirmed, end-to-end untested | Broadcom NIC reports WoL support `g` and enabled `g`. Validate from miniPC with a supervised cold-start after fan clearance. |
| Boot warnings | Diagnosed into classes, not cleared | Fan sensor 0 RPM, GT 240 unsupported driver probe, ACPI FADT mismatch, dell-SMBIOS WMI message. BIOS A18 is the released T5500 BIOS. Physical fan check and separate warning disposition are required. |
| Queue/power controller | Not implemented | MiniPC must own queue state and single-flight start/stop control. Review existing live Amortyx services first; avoid modifying active router/canary units during initial prototype. |
| Model routing | Profiles prepared for manual start | Fedora route names now map to T5500 Ultra, Turbo, Lite, plus Inkling Pro. Qwen3.6 no-draft two-replica peak C8 321.10 tok/s; Inkling Strata no-draft two-replica peak C8 195.39. See [profile setup](T5500-PROFILE-SETUP-2026-11-28.md). |
| Provider API | Not registered | T5500 endpoints are in the profile catalog; add them to the miniPC router as separate authenticated providers after direct endpoint readiness and identity checks. |
| Basalt | T5500 excluded | Basalt v0.5.7 refuses sm_70. Test the Fedora RTX 5060 Ti separately without changing current Turbo. |
| Non-LLM job classes | Not qualified | Training, image, video and audio workloads need explicit RAM/VRAM, runtime, timeout, output and concurrency profiles before routing. |

The miniPC currently has an active `amortyx-router.service`. Its repository worktree contains extensive pre-existing changes, so this audit made no source, service, or router configuration changes there. Any implementation must be isolated from those edits, start as a separate dry-run service, and be built/tested under a resource gate before deployment.

## Implementation phases

### 0. Hardware and boot clearance - BLOCKING

- [ ] Inspect the processor fan, connector, tach signal and Dell thermal-control behavior in person. Identify whether `Processor Fan: 0 RPM` is a real failure or a sensor mapping issue.
- [ ] Repair/replace any failed fan. Confirm appropriate replacement part and firmware behavior before unattended use.
- [ ] Run multiple cold boots while physically present. Record exact POST messages, fan readings and boot journal; verify CPU/GPU temperatures at idle and under sustained GPU load.
- [ ] Decide whether to remove the GT 240, leave it installed, or suppress only its NVIDIA probe safely. Confirm which display adapter the machine relies on and preserve a recovery method before touching PCI/driver configuration.
- [ ] Record the ACPI and dell-SMBIOS warnings as accepted legacy firmware messages only after checking that hardware, suspend/power and telemetry work. Do not treat A18 as upgradable absent a newer official Dell release.
- [ ] Leave WoL and any relay/PDU control disabled at the orchestrator until this phase is signed off.

### 1. Supervised start/stop qualification

- [ ] Validate WoL from the miniPC using the verified NIC MAC and both hosts on the expected VLAN/subnet. Measure power-on-to-SSH, GPU-ready, and model-ready times.
- [ ] Verify graceful OS shutdown from the miniPC and confirm the host actually powers off; a missing SSH response alone is not proof.
- [ ] Exercise failures: duplicate wake calls, delayed DHCP/network, failed GPU initialization, fan/thermal health check failure, model load failure, and timeout. Each must enter a bounded fault state, never an infinite reboot/retry loop.
- [ ] Keep a manual recovery path and make controller state durable across a miniPC/controller restart.

### 2. Isolated queue controller, dry-run first

- [ ] Map the existing miniPC router and service units, ports, health probes, config ownership, and failure recovery before choosing an integration seam.
- [ ] Prototype a separate controller service with dry-run mode. Do not edit the live Amortyx router/canary deployment until the isolated path passes a reviewable end-to-end run.
- [ ] Queue requests on the miniPC, with idempotency, expiration, cancellation, priority/fairness, bounded queue size, and prompt/payload retention policy.
- [ ] Implement one T5500 power state machine: `OFF -> STARTING -> VERIFYING -> READY -> BUSY -> DRAINING -> STOPPING -> OFF`, plus `FAULTED` from every failed gate. Coalesce concurrent wake requests.
- [ ] Dispatch only allowlisted profiles. Clients request a model or capability; they cannot choose shell commands, arbitrary paths, or power policy.
- [ ] Track request ID, selected profile, queue delay, startup time, load time, duration, tokens, exit state and resource totals. Do not log prompts, credentials or secret environment values.
- [ ] On queue expiry or boot failure, return a clear failure or deterministic Fedora/local fallback. Never leave the request pending forever.

### 3. Inference-only supervised pilot

- [x] Prepare manual-start Ultra, Turbo, Lite, and Pro profiles. Keep the new user services separate from the disabled legacy system unit; use a shared per-GPU lock across llama.cpp and Strata.
- [x] Set the T5500 throughput defaults from measured curves: Turbo no-draft C8 and Pro no-draft C8. Fedora Turbo remains on its existing MTP configuration.
- [ ] Measure the exact Fedora Ultra IQ3_S target on both GPUs concurrently; until then cap Ultra to the measured single-GPU C4 ceiling.
- [ ] Measure the copied Lite model on CPU for C1-C16 and record latency before using it as an always-on fallback.
- [ ] Register the profile endpoints in the miniPC API as distinct providers, with authenticated health/model identity probes and route-level concurrency ceilings.
- [ ] Verify CPU vision path for Inkling and any Qwen vision profile. Keep image encoder/projector off GPU only where the runtime supports and measured behavior is correct.
- [ ] Add model identity/hash, runtime version/commit, context/slot/cache types, draft config and GPU placement to each profile so numbers are reproducible.
- [ ] Re-run short, 8K, 32K and long-prompt cases, plus a 30-60 minute sustained mixed-concurrency run; monitor V100 temperature, VRAM, RAM, fan readings, server errors and thermal/power throttling.
- [ ] Run model quality checks against fixed coding, reasoning, vision and tool-use prompts before exposing a profile as a default.
- [ ] Observe queued request routing, startup/drain, service restart and fallback with a human supervising. Keep auto-shutdown disabled until the pilot completes cleanly.

### 4. Automated inference burst service

- [ ] Enable queue-triggered WoL only after phases 0-3 pass.
- [ ] Add readiness checks for host identity, network, storage space, fans/temperatures, both GPUs, expected model hash, server health, and open queue capacity.
- [ ] Add admission controls per profile and a GPU-exclusive lease. Do not overlap model load, training, image/video generation or audio work on a card without a measured coexistence policy.
- [ ] Drain before shutdown, set a minimum on-time to avoid power cycling during bursty queues, and set an idle grace period from measured workload patterns.
- [ ] Add cooldowns, max boot attempts, max session duration, energy/power accounting where measurable, and a dashboard/status endpoint.
- [ ] Keep a manual disable switch that prevents future wake requests but permits graceful drain/shutdown.

### 5. Expand beyond text inference

- [ ] Add training/experimentation profiles with bounded dataset/cache paths, CPU/RAM limits, checkpoint retention, wall-clock limits and GPU reservations.
- [ ] Add image generation after selecting a V100-supported backend and checking that its expected VRAM/quality justifies occupying one or both V100s.
- [ ] Add audio transcription/synthesis as separate profiles; benchmark CPU-only options against GPU occupancy before reserving a V100.
- [ ] Add video generation/processing only after measured runtime, RAM, disk and wall-clock requirements are known. Use queue-level cancellation and artifact cleanup/retention rules.
- [ ] Define fairness across interactive inference, background training and media jobs. Interactive requests should not wait behind a long media job unless the caller selected that policy.

## Minimum acceptance criteria before unattended operation

1. Fan/thermal state is physically cleared and remains normal across multiple cold boots and sustained load.
2. WoL start and graceful shutdown are repeatable from the miniPC, with measured timeouts and a manual recovery path.
3. State transitions survive controller restart and concurrent requests without duplicate boots or premature shutdown.
4. Boot and model failures enter `FAULTED`; no restart loop or hard power cut occurs.
5. Every accepted job has a bounded queue wait, runtime, output limit and explicit result/failure state.
6. GPU/model selection is allowlisted and exclusive; current Fedora Turbo and the miniPC's existing routing remain unchanged until a reviewed cutover plan exists.
7. The pilot has representative quality, latency, throughput, thermal and sustained-stability results, not only 128-token microbenchmarks.

## Handoff

The T5500 is benchmark-ready for supervised sessions but not unattended power automation. Start the next work with the physical fan/POST diagnosis, then a supervised WoL cold-start. The miniPC controller should begin as an isolated dry-run service after reviewing its currently active queue/router stack. Keep Fedora Turbo untouched while Basalt and the Turbo2 candidate are tested separately on Fedora.
