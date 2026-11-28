# T5500 model routes and GPU allocation

**Updated:** 2026-11-28
**Status:** route profiles prepared; large-model services remain manual-start only. T5500 cold-start automation is still blocked by the unresolved processor-fan/POST warning.

This profile set mirrors Fedora's public route names and adds Inkling 2 Mini as **Pro**. The model identity is shared across hosts; runtime, context geometry and replica count are hardware-specific. The Fedora Turbo service is unchanged.

## Route catalog

| Route | Model/runtime on T5500 | Default placement | Per-replica settings | Measured T5500 ceiling | State |
|---|---|---|---|---:|---|
| `Turbo` | Qwen3.6-35B-A3B REAP-attnQ4K; llama.cpp | One full copy per V100 | 128K aggregate context, 4 slots (32K each), Q4_0 K/V, FA, CPU mmproj, no draft | **321.10 tok/s aggregate at C8** across two copies; stop at C9 | Configured for manual start |
| `Ultra` | Fedora's exact Qwen3.8-27B GSQ-RCO IQ3_S-MTP; llama.cpp | One full copy on one V100; the other card can host another route | 128K aggregate context, 4 slots, Q4_0 K/V, FA, CPU mmproj; MTP disabled on T5500 because the IQ3_S MTP attempt stalled | **54.79 tok/s at C4 on one V100**; dual-copy aggregate was not measured | Configured for manual start; dual throughput remains unqualified |
| `Lite` | Qwen3.8-2B Q4_K_M; llama.cpp CPU | Host CPU/RAM, no GPU lease | 128K aggregate context, 4 slots | Not measured on T5500 | Model copied; configured for manual start |
| `Pro` | Inkling 2 Mini SQ-10; Strata 0.2.20/build 0.1.66 | One full copy per V100; vision encoder on CPU | 128K context, 4 slots, K8/V4 KV; drafting off | **195.39 tok/s aggregate at C8** across two copies; stop at C9 | Existing workers retargeted to Pro; configured for manual start |

The `C` value is active requests across the whole route. A dual-replica profile has four slots on each GPU. Throughput is aggregate across active requests, not the speed of one answer. The default GPU profiles allocate 128K context per server, so a four-slot instance provides 32K context per request. Long-context requests should use a single slot or another qualified long-context profile; do not advertise 128K per request on the four-slot profile.

`Turbo` deliberately uses the T5500's measured no-draft configuration. Fedora Turbo currently uses the native MTP3 path and keeps its own context/service settings. This is an engine configuration difference under one stable route identity. The T5500 audit measured 279.29 tok/s at C6 with MTP3, versus 321.10 tok/s at C8 without drafting. For low-concurrency work, one V100's C1 response rate was about 60 tok/s either way. An optional MTP profile can be added if its Fedora parity is more valuable than the measured T5500 aggregate peak.

`Ultra` uses the exact Fedora IQ3_S target and projector file, but the T5500 MTP profile is not enabled: the fixed-offload attempt failed to allocate its draft cache and the auto-fit attempt stalled during prefill. No-draft IQ3_S is the tested T5500 fallback. The measured single-V100 curve stops at C5 after a 17% drop from C4. A two-GPU Ultra capacity number is not claimed until that exact variant is measured on both cards.

`Lite` is intentionally CPU-resident so it remains available while either V100 runs Turbo, Ultra, Pro, or a media job. Its T5500 latency and C1-C16 capacity are still to be measured before it becomes a default agent route.

## Endpoints

All T5500 llama.cpp endpoints require the existing protected key file `/etc/t5500/llama-api-key`. Pro uses Strata's existing per-instance key. No key is stored in this repository.

| Route | Endpoint(s) | API model ID |
|---|---|---|
| Turbo | `http://192.168.0.203:8180/v1`, `http://192.168.0.203:8181/v1` | `Turbo` |
| Ultra | `http://192.168.0.203:8182/v1`, `http://192.168.0.203:8183/v1` | `Ultra` |
| Lite | `http://192.168.0.203:8186/v1` | `Lite` |
| Pro | `http://192.168.0.203:8084/v1`, `http://192.168.0.203:8085/v1` | `Pro` |

The route catalog in [`t5500-profile-services/profile-catalog.yaml`](t5500-profile-services/profile-catalog.yaml) is the source for endpoint names, model identity, modality, measured admission limits and GPU exclusivity. The systemd units are deployment artifacts, not a router: the miniPC API must register each endpoint as a separate provider and must probe readiness/capacity before dispatch. A route must fail closed if the requested model ID is not the model actually loaded.

## How to assign the second V100

Treat each V100 as an exclusive lease. The service units use separate per-GPU `flock` locks shared by llama.cpp and Strata, so a second large model cannot load over a model already using that card. The old root-level `t5500-llama.service` remains disabled and is outside this lease mechanism; keep it disabled while the profile set is used.

| Queue/job shape | GPU 0 | GPU 1 | Expected effect |
|---|---|---|---|
| Turbo backlog | Turbo replica | Turbo replica | Measured peak: 321.10 aggregate tok/s at C8. This is the best measured general-purpose burst profile. |
| Pro backlog or vision tasks | Pro replica | Pro replica | Measured peak: 195.39 aggregate tok/s at C8; vision encoder stays on CPU. |
| Mixed model demand | Turbo or Ultra | Pro or Ultra | Keeps two capabilities available; each gets one-GPU capacity. This mode has not been benchmarked for interference/thermal effects. |
| One model plus image generation | Active route replica | Image-generation job | Keeps inference available on one GPU while the other is leased to media. No V100 image-generation stack has been qualified yet. |
| Training/video job | Explicit job profile | Explicit job profile or idle | Reserve both cards unless its tested memory/runtime footprint allows safe single-card use. |
| Small fallback requests | Lite on CPU | Any GPU route | No GPU capacity lost; Lite performance on the T5500 is unmeasured. |

Duplicating one model across both cards raises aggregate capacity for independent requests. It does not make one request twice as fast. Splitting one model across both V100s is not the default: it raises per-request memory capacity but gives up independent replicas and the strongest measured throughput. Use a split only for a model that cannot fit on one card.

## API and agent policy

The agent may request a public profile or capability, for example `Turbo`, `Ultra`, `Lite`, `Pro`, `vision`, or `image-generation`. A deterministic scheduler maps that request to an allowlisted profile and GPU lease using queue depth, request context, readiness, measured admission limits, and job priority. The agent must not choose a shell command, model path, GPU index, arbitrary runtime flag, or power action.

For inference, start with these route-level admission ceilings:

- Turbo dual-replica: C8 aggregate; queue beyond C8 rather than launching a ninth active generation.
- Pro dual-replica: C8 aggregate; queue beyond C8.
- Ultra: C4 on a single V100 until the exact dual-replica curve is measured; do not send more than 32K prompt tokens per request on the four-slot profile.
- Lite: keep CPU concurrency bounded until its latency curve is measured.

Before switching a card, drain its active requests, stop the old process, verify VRAM release, acquire the lease, start the new profile, and verify model ID, health, context and GPU placement. When stopping a burst session, drain all profiles first. The future power controller remains disabled until the fan/POST condition and supervised WoL cold start are cleared.

## Fedora transfer plan

Fedora Ultra/Turbo/Lite identities are retained. Pro is Inkling SQ-10. Do not change Fedora Turbo while its API is serving requests. In a maintenance window, keep a copy of the current Turbo systemd drop-in, wait for zero active API work, test Inkling as an isolated `Pro` profile on the RTX 5060 Ti, then compare quality, tool use, vision, context latency and sustained thermals. Basalt is a separate Blackwell-only arm. Promote a new default only after direct and routed API behavior both pass.

Qwen3.8-Flash-Next is not included in these four T5500 presets. Its tested GGUF failed to load in the T5500 llama.cpp build, and the large full-weight variants do not fit in V100 VRAM. Keep it as an isolated Fedora/Blackwell Strata or Basalt experiment.

## Deployment and current status

Versioned service templates and the catalog are in [`t5500-profile-services/`](t5500-profile-services/). They are installed under `/home/mkinney/.config/systemd/user/` on the T5500. The Lite GGUF and Ultra projector were copied from Fedora; their SHA-256 values match the source. The exact Turbo target/projector and Ultra target hashes also match the Fedora files. Existing Pro launch definitions were backed up, then changed to model ID `Pro`, drafting off, four slots, and the benchmarked 128K context.

On 2026-11-28, `systemd-analyze --user verify` passed for all seven units. A mixed Turbo-GPU0 plus Ultra-GPU1 startup returned the correct API model IDs and healthy endpoints concurrently (12,947 MiB and 14,669 MiB GPU memory; peak GPU temperatures 46 C and 44 C). Pro on GPU0 returned model ID `Pro` and passed health. Lite returned model ID `Lite` using CPU. All smoke-check units were stopped afterward, and both GPUs returned to 0 MiB used. These were startup/identity checks, not a new throughput or quality run.

All profile units are disabled so they do not load models automatically at user login. Start only the desired profile manually with `systemctl --user start <unit>` during supervised use. The fan sensor still reads 0 RPM, so do not enable unattended boot or wake-on-queue. The miniPC API has not yet been changed to register or schedule these providers.
