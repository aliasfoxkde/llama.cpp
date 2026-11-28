# T5500 Burst Compute Audit

**Captured:** 2026-11-27 (local time; some host files are timestamped 2026-11-28 UTC)
**Scope:** T5500 hardware and boot audit; measured local inference candidates; runner compatibility; Fedora transfer notes; burst-worker readiness.

**Follow-up (2026-11-28):** Manual-start `Ultra`, `Turbo`, `Lite`, and Inkling `Pro` profiles are now installed on the T5500. Turbo and Ultra passed a concurrent one-per-GPU health/model-identity smoke check; Pro and Lite passed individual checks. The services were stopped afterward and both GPUs returned to 0 MiB. See the [profile setup](T5500-PROFILE-SETUP-2026-11-28.md) and [service units/catalog](t5500-profile-services/). The miniPC API is not yet registered with these endpoints, and the 0 RPM fan warning still blocks unattended power control.

## Decision summary

| Use case | Best evidence so far | Finding |
|---|---|---|
| Best measured throughput on T5500 | Qwen3.6-35B-A3B Turbo model, llama.cpp no draft, two independent full-model GPU replicas, C8 | 321.10 aggregate generated tok/s; each request averages 40.42 tok/s at C8. The GPU pair is serving two copies, not splitting one model over both cards. |
| One-GPU Qwen3.6 burst | Same model and settings, one V100 | C4 peak: 171.78 tok/s on GPU0, 169.51 on GPU1. At C1: 59.00 and 63.18 tok/s. |
| Inkling 2 Mini | Strata SQ-10, vision pack on CPU, two independent GPU replicas | C8 peak 195.39 aggregate tok/s without DSpark and 194.65 with DSpark; each client averages 24.91 and 24.74 tok/s respectively. DSpark did not improve aggregate capacity in this run. |
| Qwen3.8-27B | llama.cpp IQ3_XXS MTP, two independent V100 replicas | At C8: 145.19 aggregate tok/s. MTP was materially faster than no draft at the same C8 setup (95.94 tok/s), but the exact draft window used by this earlier run was not retained. The larger UD-Q3_K_XL file loaded on one V100 but reached only 4.11 aggregate tok/s at C4. |
| Qwen3.8-Flash-Next | No successful T5500 inference run | The 45 GiB GSQ-RCO GGUF is incompatible with this llama.cpp build (`token_embd.weight` missing). Its resident weights also exceed both one and two V100s. This is a candidate for the Fedora Blackwell Basalt test, not a qualified T5500 profile. |
| Basalt on T5500 | Basalt v0.5.7 probe | Refused before loading a model: V100 is sm_70; Basalt requires an sm_120 main card. No Basalt throughput result exists for T5500. |

**Recommended burst profile:** preserve Fedora Turbo. For maximum Qwen3.6 aggregate capacity, start with two no-draft llama.cpp replicas (one per V100), admission near C8; measured 321.10 tok/s, with 40.42 tok/s per request. MTP3 is a near tie at C6 (287.45 versus no-draft 279.29), and gives a small single-GPU C4 gain, but it did not beat the no-draft C8 aggregate peak. For an Inkling alternative, use two Strata SQ-10 replicas with CPU vision; start at C8 only for aggregate throughput, and use C1-C4 for a better latency/quality balance. These are benchmark candidates, not yet production endpoints.

## Hardware and boot audit

| Component | Observed state |
|---|---|
| Host | Dell Precision T5500, BIOS A18, release date 2018-10-15, Ubuntu 22.04, kernel 6.8.0-147 |
| CPU / RAM | Xeon X5675, 12 logical CPUs; 94 GiB RAM, about 92 GiB available while idle; 8 GiB swap unused |
| GPUs | 2 x Tesla V100-SXM2-16GB, sm_70, 16 GiB each; NVIDIA driver 580.178.04 / CUDA driver API 13.0 |
| Storage | 937 GiB root volume, about 230 GiB free at audit |
| NIC / WoL | Broadcom BCM5761 Gigabit on enp6s0, MAC `14:fe:b5:f1:30:cf`; `Supports Wake-on: g`, `Wake-on: g`; WoL is enabled |
| LLM service | `t5500-llama.service` is disabled and inactive. It had `Restart=on-failure`, `RestartSec=30s` and was repeatedly failing. It remains disabled so it cannot restart the old model unexpectedly. |

### Boot warnings and fan fault

The latest captured boot log shows several separate conditions:

1. **Fan telemetry / hardware fault:** `Processor Fan: 0 RPM` while idle; motherboard fan reported 1891 RPM against a 1500 RPM sensor maximum, chipset fan 4539 RPM against 3700 RPM. This may be failed/misreported tach telemetry or a fan/control problem; remote inspection cannot distinguish them. Treat as a hardware fault until physically checked and cold-boot/sustained-load verified.
2. **Legacy GPU probe:** the installed NVIDIA 580 driver explicitly ignores the GeForce GT 240 at PCI `23:00.0` because that GPU needs the 340.xx legacy driver. Its failed probe emits an additional kernel warning. The two V100 devices initialize and work. Do not remove/blacklist this device remotely until console/display impact and recovery are planned.
3. **Firmware/SMBIOS messages:** ACPI reports an FADT/Gpe0Block length mismatch, and `dell-smbios` says its WMI interface is unsupported and suggests a newer BIOS. The system is already on Dell's released T5500 A18 BIOS; Dell's BIOS listing identifies A18 as the T5500 BIOS package ([Dell BIOS A18](https://www.dell.com/support/home/en-au/drivers/driversdetails?driverid=8vjhv)). These messages are distinct from the fan telemetry and GT 240 probe.

**Power automation gate remains closed:** WoL is technically available, but unattended start must wait for physical fan diagnosis and repeated successful cold boots. Do not reboot remotely as part of further inference work until that gate is cleared. The power controller must also perform post-boot fan, temperature, GPU, disk, and model-health checks before it admits work.

## Benchmark method and comparability

- llama.cpp binary on T5500: local build `0.4.1-dev`, commit `b23efaa`.
- Most Qwen3.8 and Qwen3.6 sweeps used a 131072-token total context budget, Q4_0 K and V cache, Flash Attention enabled, batch 1024 / ubatch 256, 6 CPU threads (12 batch threads), and four server slots (`-np 4`). Thus each slot had 32768 context tokens. The p16 sweeps used sixteen slots and 8192 tokens per slot. This is a 128K **aggregate server context** profile, not 128K for every concurrent request.
- Qwen3.6 used `--spec-type draft-mtp --spec-draft-n-max 3 --spec-draft-ngl auto`, target and draft K/V at Q4_0, `-ngl auto --fit on --fit-target 512`, with the matched F16 mmproj on CPU. The target and projector SHA256 matched the Fedora files: `753bba88d4c361b919126a579326fcd9ccfabf8eefe052251a7330e89c38d479` and `71f3cbc1f7cc0f30d09d41cfa924c0060827ebc33bf15ace7e86661e856f0160`.
- Installed Strata CLI reports `0.2.20 (build 0.1.66)`; the test launcher uses the `0.1.66` terminal tree. Its update state did not record the resolved engine release ID, so pin that engine build before relying on rerun deltas.
- Streaming requests asked for 128 generated tokens. Aggregate TPS is total generated tokens divided by the batch's wall time. Request TPS is each request's generated tokens divided by its latency. TTFT and latency are means unless a p95 is explicitly called out in the raw JSON.
- Concurrency increased until aggregate throughput fell by more than 5% from that sweep's peak, except p16 sweeps intentionally ran through C16. Results are single sweep observations, not multi-run confidence intervals. Prompt text, runtime path, draft type, slot count, and cache state differ between some historical runs; the report preserves these differences instead of claiming a strict head-to-head.
- Two-GPU *replica* tests run one complete model instance on each V100 and route requests across them. This answers the user's throughput question: aggregate capacity rises while a single request does not become twice as fast. It is different from tensor/layer splitting one model across both GPUs.

## Measured curves

All throughput values below are aggregate generated tokens/s by concurrency C1..Cn. A bold peak is the best measured point. The run stopped at the first >5% drop after a peak, unless marked `full C1-C16`.

### Qwen3.6-35B-A3B: exact Turbo target model, T5500

Exact Turbo model and mmproj were copied to the T5500 for testing; their SHA256 values matched Fedora. Fedora's Turbo service/configuration was not changed. T5500 profile used llama.cpp MTP3, CPU vision, Q4_0 K/V, FA on, 128K aggregate context and four slots per GPU replica.

| Placement | C1..Cn aggregate tok/s | Peak | Per-request TPS at peak | Mean TTFT / latency at peak | Stop |
|---|---|---:|---:|---:|---|
| GPU0 only | 59.00, 116.12, 146.48, **171.78**, 150.68 | 171.78 @ C4 | 43.01 | 0.451 / 2.976 s | C5, -12.3% |
| GPU1 only | 63.18, 115.04, 143.86, **169.51**, 146.94 | 169.51 @ C4 | 42.44 | 0.455 / 3.016 s | C5, -13.3% |
| Two full replicas | 63.25, 122.96, 177.06, 231.19, 244.02, **287.45**, 264.24 | 287.45 @ C6 | 48.12 | 0.397 / 2.660 s | C7, -8.1% |

At C1, latency/TTFT were 2.166/0.927 s on GPU0, 2.023/0.762 s on GPU1, and 2.020/0.778 s with two replicas. Two replicas reached about **1.67x** the one-card C4 peak at C6, with 50% more simultaneous requests than C4; it did not double per-request decode speed. At C6 each V100 handles roughly three requests concurrently, and request TPS falls from ~63 at C1 to ~48 tok/s.

#### Same target, no draft and DFlash2 controls

These runs use the same copied Qwen3.6 target/mmproj, Q4_0 caches, CPU vision projector, 128K context, p4, and `-tb 12`. DFlash2 uses its Q4_K_M draft file with n-max 4. Each dual result uses one independent full target/draft replica on each V100.

| Draft / placement | C1..Cn aggregate tok/s | Peak | Per-request rate and latency at peak | Stop |
|---|---|---:|---|---|
| No draft, GPU0 | 59.71, 128.33, 154.56, **164.47**, 138.50 | 164.47 @ C4 | 41.16 tok/s; TTFT 0.447 s; latency 3.110 s | C5, -15.8% |
| No draft, GPU1 | 59.18, 126.09, 152.48, **166.46**, 136.54 | 166.46 @ C4 | 41.65 tok/s; TTFT 0.442 s; latency 3.073 s | C5, -18.0% |
| No draft, two replicas | 59.51, 116.38, 192.25, 247.47, 255.55, 279.29, 287.06, **321.10**, 239.04 | 321.10 @ C8 | 40.42 tok/s; TTFT 0.509 s; latency 3.167 s | C9, -25.6% |
| DFlash2 n-max 4, GPU0 | 59.54, 106.63, 147.47, **167.68**, 148.52 | 167.68 @ C4 | 41.96 tok/s; TTFT 0.454 s; latency 3.050 s | C5, -11.4% |
| DFlash2 n-max 4, two replicas | 59.78, 117.29, 162.70, **216.38**, 204.12 | 216.38 @ C4 | 54.45 tok/s; TTFT 0.292 s; latency 2.351 s | C5, -5.7% |

At single-GPU C4, MTP3 was about 4.4% faster than no draft (171.78 vs 164.47 tok/s); DFlash2 was about 1.9% faster (167.68). At two replicas and C6, MTP3 reached 287.45 vs no draft 279.29 tok/s, with almost identical mean latency (2.660 vs 2.650 s). No draft then scaled to 321.10 at C8; MTP3 did not. DFlash2 peaked earlier at C4 and reduced the measured two-replica ceiling. For throughput, the best T5500 setting is **two no-draft replicas**; MTP3 is a reasonable single-card profile when its small C4 edge matters. DFlash2 is not the aggregate-throughput choice on these V100 runs.

### Qwen3.8-27B: llama.cpp IQ3_XXS

The main complete matrix is the IQ3_XXS target GGUF, Q4_0 K/V and 128K total context. Draft/no-draft and p4/p16 runs are separated because their slot capacity differs.

| Profile | C1..Cn aggregate tok/s | Peak | Stop / note |
|---|---|---:|---|
| One V100, IQ3_S-MTP file used as target, draft disabled, p4 | 22.34, 37.40, 50.31, **54.79**, 45.45 | 54.79 @ C4 | C5, -17.0%; at C4 each request averaged 13.70 tok/s, TTFT 1.356 s and latency 9.342 s |
| One GPU, no draft, p4 | 21.06, 35.13, 47.81, **51.44**, 43.28 | 51.44 @ C4 | C5, -15.9% |
| Two full replicas, no draft, p4 each | 24.83, 41.97, 61.48, 68.84, 82.60, **95.94**, 87.92 | 95.94 @ C6 | C7, -8.4% |
| One GPU, MTP, p4 | 29.23, 42.46, 59.37, **69.66**, 62.19 | 69.66 @ C4 | C5, -10.7% |
| Two full replicas, MTP, p4 each | 29.54, 58.55, 62.68, 83.28, 96.42, 109.27, 124.69, **145.19**, 113.57 | 145.19 @ C8 | C9, -21.8% |
| One GPU, no draft, p16 | 21.41, 35.72, 48.72, 52.46, 61.19, 63.37, 66.97, 65.40, 65.59, 69.90, 74.09, 76.40, 82.56, 83.94, 86.88, **89.07** | 89.07 @ C16 | Completed C16; no >5% drop from running peak |
| Two full replicas, no draft, p16 each | 21.25, 42.00, 52.25, 68.83, 82.89, 94.34, 95.38, 105.55, 109.98, 118.80, 114.83, 122.81, 120.02, 126.27, 123.52, **127.75** | 127.75 @ C16 | Completed C16; saw local declines but recovered |

The `p4` MTP C8 145.19 tok/s is the strongest Qwen3.8-27B result in this matrix. Its per-request TPS was 18.18 tok/s at C8 and mean latency 6.85 s. P16 allows more admitted work and rises to 89.07 on one card / 127.75 on two, but per-request latency becomes much higher; this is aggregate service capacity, not a low-latency setting.

#### Qwen3.8-27B draft sweeps

| Draft / placement | Concurrency results | Finding |
|---|---|---|
| MTP n-max 1 | C1 28.98; C8 91.52 tok/s | Mean acceptance 71.43%; C8 mean TTFT 2.519 s and latency 10.487 s |
| MTP n-max 2 | C1 31.41; C8 94.94 tok/s | Mean acceptance 64.07%; C8 mean TTFT 2.541 s and latency 9.923 s |
| MTP n-max 3 | Incomplete/inconsistent fresh sweep | A C1 connection-refused error occurred; don't combine this run with the earlier MTP p4 curve because launch parameters differed and the older exact n-max was not retained |
| MTP n-max 4..8 | Startup failure | No usable throughput sample; CUDA graph/OOM evidence at n-max 3 in this fresh launch family, larger values exited at startup |
| DFlash2 IQ3_XXS, one GPU | C1..C12: 28.35, **40.65**, 40.62, 40.27, 40.11, 40.13, 39.54, 38.83, 39.05, 38.80, 38.74, 38.50 | Peak C2; no sustained scaling |
| DFlash2 IQ2_S, one GPU, p2 | C1..C16: 26.43, 31.92, 36.58, **37.69**, 37.55, 37.45, 36.47, 36.70, 36.92, 36.67, 36.54, 36.55, 37.09, 36.66, 37.02, 36.63 | Peak C4, then flat within noise; low quant changes memory fit, not the general throughput ceiling |
| DFlash2 IQ2_S, two replicas, p2 | C1..C3: 26.33, **52.65**, 47.38 | Peak C2; stop C3 after >5% fall |

The available sweep does **not** establish the best MTP draft window from 1 through 8. Only n-max 1 and 2 completed a comparable fresh C1/C8 check; the earlier p4 MTP runs lack the exact n-max metadata. Do not describe n-max 3 as a proven sweet spot for Qwen3.8-27B.

An additional one-GPU IQ3_S check used the 12.12 GB `IQ3_S-mtp.gguf` file. With no draft mode, it loaded at 128K aggregate context and peaked at 54.79 tok/s at C4. Enabling `--spec-type draft-mtp --spec-draft-n-max 3` with fixed `-ngl 99` failed to allocate a 2394 MiB recurrent-state cache. With automatic GPU-layer fitting, the model and MTP context loaded (about 13.5 GiB used on GPU0, GPU1 idle), but the first request was still processing after more than two minutes, with prompt progress stuck at 187 of 229 tokens. I interrupted the run before the client's 180-second timeout; it has no valid throughput point. Treat IQ3_S MTP3 at 128K as not qualified. The no-draft curve is preserved in [`qwen38-iq3s-gpu0-no-draft-results.json`](t5500-burst-results/qwen38-iq3s-gpu0-no-draft-results.json).

#### Larger Qwen3.8-27B UD-Q3_K_XL

This 13.15 GB file loaded on GPU0 with `-c 131072 -np 4`, Q4_0 K/V, FA on and automatic GPU fitting; it occupied about 15.18 GiB. Its C1..C6 aggregate curve was **3.53, 3.86, 4.04, 4.11, 4.02, 4.06 tok/s**. The C4 high is 4.11 tok/s; the first decline was C5 (-2.2%), and C6 returned to 4.06. The C4 mean request rate/TTFT/latency was 1.03 tok/s / 4.465 s / 124.651 s. C5 mean latency was 131.657 s and p95 TTFT 125.883 s; C6 mean latency was 146.704 s and p95 was 189.034 s. Throughput stayed flat while latency worsened, so the run ended at C6 rather than spending several more minutes per point to extend a flat curve. This is not competitive with the IQ3_XXS p4 curve (51.44 aggregate at C4). See [`qwen38-q3kxl-gpu0-p4-results.json`](t5500-burst-results/qwen38-q3kxl-gpu0-p4-results.json).

### Inkling 2 Mini SQ-10: [Strata pack](https://huggingface.co/strata-engine/Inkling-2-Mini-Strata), vision on CPU

The tested file was `Inkling-2-Mini-SQ-10.strata`, max context 131072. Vision encoder was kept on CPU. The Strata model was run once per GPU for dual-GPU results, not sharded as a single model. Each client generated 128 tokens.

The pack card lists SQ-10 as a 10.47 GB download designed for 12 GiB cards and reports a 92.35% match to the original on its next-token comparison. It lists SQ-15 at 14.35 GB / 16 GiB with a 96.68% match. Those are model-card figures, not this audit's task-quality measurements; SQ-15 is not present in the tested T5500 inventory. The separate [Unsloth GGUF pack](https://huggingface.co/unsloth/Inkling-2-Mini-GGUF) is another format/runtime candidate, not the file used for these Strata results.

| Placement / draft | C1..Cn aggregate tok/s | Peak | C1 and peak mean TTFT / latency | Stop |
|---|---|---:|---|---|
| One V100, no draft | 40.81, 58.41, 75.40, **96.72**, 77.69 | 96.72 @ C4 | C1 ~0.25 / 3.13 s; C4 ~0.20 / 4.9 s | C5, -19.7% |
| Two full replicas, no draft | 43.98, 80.56, 100.31, 114.03, 131.85, 155.82, 168.76, **195.39**, 137.96 | 195.39 @ C8 | C1 0.24 / 2.91 s; C8 0.10 / 5.15 s | C9, -29.4% |
| Two full replicas, DSpark | 28.01, 55.96, 86.88, 115.12, 130.55, 155.39, 172.43, **194.65**, 137.22 | 194.65 @ C8 | C1 0.33 / 4.57 s; C8 0.125 / 5.18 s | C9, -29.5% |

Two replicas deliver about **2.02x** the single-card C4 peak at C8 for no-draft and ~2.01x with DSpark. At C8, per-request output rates are ~24.4-24.7 tok/s. DSpark loses at low concurrency (28.01 vs 43.98 tok/s at C1) and is effectively tied at C8. Leave drafting off for this measured profile unless later longer-form tests show a quality or latency benefit. The Strata CLI exposed `auto|dspark|off`; this test did not expose an acceptance/window sweep comparable to llama.cpp `n-max`.

### Model files present and tested variants

| Model | Local artifacts observed | T5500 coverage in this report |
|---|---|---|
| Qwen3.8-27B | IQ2_S-MTP 9.61 GB; IQ3_XXS-MTP 10.44 GB; IQ3_S-MTP 12.12 GB; UD-Q3_K_XL 13.15 GB; UD-Q6_K_XL 25.30 GB; separate MTP 1.37 GB and DFlash2 1.14 GB artifacts | Full concurrency curves primarily IQ3_XXS; IQ3_S no-draft curve and MTP3 load/stall check; IQ2_S DFlash2 curve; UD-Q3_K_XL C1-C6 on one V100. UD-Q6_K_XL was inventory-only. |
| Qwen3.6-35B-A3B Turbo | REAP-attnQ4K Q3_K_XL target 12.7 GB; F16 mmproj 0.90 GB; DFlash2 Q4_K_M draft 0.30 GB | Exact target + projector SHA256 matched Fedora; llama.cpp no-draft, MTP3 and DFlash2 measured on one/two replicas. |
| Qwen3.8-Flash-Next | GSQ-RCO 3.5-bit single file 47.94 GB; REAP256-duo ~61.95 GB; REAP320 ~69.0 GB; Strata IQ3_S ~83.6 GB; mmproj ~0.91 GB | llama.cpp load rejection for the 47.94 GB file. Other quant files were inventory-only; no Flash-Next decode result. |
| Inkling 2 Mini | Strata SQ-10 10.47 GB; separate vision pack 0.64 GB; [GSQ-RCO GGUF](https://huggingface.co/abenzerps/Inkling-2-Mini-GSQ-RCO-GGUF) IQ3_XS 11.64 GB; GGUF mmproj 0.64 GB; DSpark file 0.50 GB | Strata SQ-10 text serving with vision encoder on CPU, one/two replicas and DSpark on/off. Stock llama.cpp rejected `inkling2_loop`; GGUF/DSpark variant not separately tested on the T5500 in this matrix. |

Presence is not qualification: variants listed as inventory-only still need runtime load tests before choosing them.

### Qwen3.8-Flash-Next

Local T5500 files include a 47.94 GB single-file GSQ-RCO 3.5-bit GGUF and larger split REAP/Strata variants. A trial used the 47.94 GB file with llama.cpp `-c 131072 -np 1 -ngl auto --fit on -ctk q4_0 -ctv q4_0 -fa on`. Model loading immediately failed with `check_tensor_dims: tensor 'token_embd.weight' not found`; the fit fallback failed identically. No tokens were generated and GPU memory stayed idle. This is a format/architecture incompatibility in this build, not an out-of-memory measurement. With 16 GiB per V100, the full 47.94 GB weight file also cannot be resident on a single card; the dual 32 GiB total remains below the file size even before cache/runtime overhead. Host-RAM expert-offload viability remains unmeasured because this exact GGUF was rejected before inference.

### Basalt

Basalt v0.5.7 was tested with `basalt-probe` against the local Inkling SQ-10 model. Probe returned exit status 2: `GPU 0 ... Tesla V100-SXM2-16GB is sm_70; the main card must be sm_120`. It rejected the hardware before model initialization. Basalt's platform page currently names NVIDIA Blackwell sm_120 as its supported GPU target ([Basalt platform matrix](https://github.com/jesdga95/basalt/blob/main/docs/platforms.md)). Therefore the T5500 has no Basalt performance result, including for Inkling, Qwen3.8-27B or Flash-Next. Test Basalt on Fedora's RTX 5060 Ti in a controlled maintenance window; first confirm VRAM availability and model pack compatibility.

## Runtime choices: what fits this hardware

| Runtime | T5500 V100 status | Fedora RTX 5060 Ti status / next step |
|---|---|---|
| llama.cpp | Installed build runs Qwen3.8-27B and Qwen3.6-35B-A3B; custom IQ3_XXS/IQ2_S MTP/DFlash2 measured. Stock build rejects Inkling `inkling2_loop` and the tested Flash-Next tensor layout. | Existing local Blackwell build is the baseline. Continue Turbo2 testing without changing Turbo. Basalt is the requested additional Blackwell-specific path. |
| Strata | Installed V100-compatible Strata runtime measured Inkling SQ-10 with CPU vision. Not established for every listed Qwen/Flash-Next pack. | Candidate for Strata-native model files; exact model and CUDA/driver/build need pinning before comparing with Basalt. |
| Basalt | Not supported on sm_70; probe refusal is conclusive for these V100 cards. | Blackwell is its stated main-GPU target; test on RTX 5060 Ti, preserving a copy of current Fedora Turbo config and scheduling a GPU-free window. |
| vLLM | Current official docs require CUDA compute capability 7.5+; V100 is 7.0, so current upstream vLLM is not an officially supported T5500 choice ([vLLM GPU requirements](https://docs.vllm.ai/en/latest/getting_started/installation/gpu/index.html?device=cuda)). Older vLLM releases listed V100 but are a legacy stack and were not installed/tested. | Blackwell is within the current generation targets; model/checkpoint, quantization and speculative support still need qualification. Avoid assuming GGUF support. |
| SGLang | Current upstream hardware list does not list V100; it lists A100/Hopper and RTX 30/40/50 series. A community V100 setup report notes sm_70 compatibility gaps in bundled components. No installation or runtime test was made ([SGLang supported hardware](https://github.com/sgl-project/sglang), [community V100 notes](https://github.com/sgl-project/sglang/issues/37349)). | Blackwell RTX 50 is listed. Test only if the model has a supported native checkpoint/quant and after Basalt/llama.cpp comparison. |

## Fedora transfer and model decisions

- **Turbo remains untouched.** Fedora serves the existing Qwen3.6-35B-A3B Turbo on its RTX 5060 Ti; the T5500 benchmark used a byte-identical target model and mmproj copy. This validates model-level behavior, not identical performance: Blackwell has different kernels, memory bandwidth and a single 16 GiB card, while the T5500 has two V100s and 94 GiB host RAM.
- **Current Turbo reference sample:** three fresh single-stream 128-token requests on Fedora measured 130.99, 151.77 and 154.75 tok/s (mean 145.84), mean latency 0.883 s and mean TTFT 0.082 s. Fedora currently uses the same target model with MTP3 and Q4_0 K/V, but at a 256K context and one serving slot; this is not a same-run A/B against the T5500's 128K/four-slot profile. On T5500, one V100 gives 59.00-63.18 tok/s at C1; two full replicas at C1 remain about 63 tok/s because only one request is active, and reach 287.45 tok/s aggregate at C6. The Fedora single-stream profile is roughly 2.3x faster per request than one T5500 V100 in these separate samples.
- **Turbo2 candidate:** use the exact Qwen3.6 target first as a control, then test Inkling SQ-10 as a separate alias/configuration. Do not overwrite the current service. For Fedora, replay the same 128-token prompt and concurrency matrix, then test realistic long prompts/context, vision, tool calls, and quality before promoting a model.
- **Throughput vs latency:** T5500 replica results show two whole models raise aggregate capacity; they do not make one generation twice as fast. A queue/router should route independent requests to idle replicas and respect measured C6 (Qwen3.6) or C8 (Inkling) throughput points; lower concurrency is better for response latency.
- **Flash-Next:** not a Fedora baseline candidate until model pack + runtime is confirmed. The large parameter count and RAM requirements make the T5500 host a possible CPU-offload test bed only after a supported format/runtime is found. Fedora's lower system RAM makes this candidate less transferable, even though its RTX 5060 Ti compute may decode faster when model weights fit.
- **Model intelligence is not benchmarked here.** Throughput, successful loading, and parameter count do not establish reasoning quality. Compare answer correctness on a fixed coding/reasoning/vision/tool-use set before selecting the default.

## Burst-worker readiness and operating design

The always-on miniPC should own queue state and power orchestration; the T5500 should be a cold-standby worker. The existing planning baseline is [T5500 on-demand inference plan](T5500-ON-DEMAND-INFERENCE-PLAN.md). This audit adds a current inventory and the following implementation gates in [the roadmap](T5500-BURST-COMPUTE-ROADMAP.md):

1. Keep automatic start disabled until the fan issue is physically diagnosed and repeated cold boots are clean.
2. Verify WoL end to end from the miniPC, with one manual recovery path. WoL capability is confirmed but a cold start has not yet been validated.
3. Build one allowlisted job service with a queue, TTL/cancellation, idempotency, single-flight power transitions, and auditable state. Start with inference only.
4. After boot, verify host health, GPU state, fans/temperatures, storage, model identity and endpoint health before accepting requests.
5. Drain requests before graceful OS shutdown; use cooldowns and maximum uptime/energy budgets. Never power-cut a running host.
6. Add training and media (image/video/audio) as distinct resource profiles after inference is reliable. Require GPU reservations, disk/RAM budgets, timeouts, artifacts, and one workload class at a time until measured coexistence exists.
7. Feed measurements back to routing: choose Fedora for short-latency/Blackwell-compatible work; T5500 for queued burst jobs, V100-supported profiles, extra replicas, or CPU-RAM-heavy experiments; return explicit queued/starting/ready/failed status.

## Evidence files and limits

Raw llama.cpp sweep JSON is preserved under [`t5500-burst-results/`](t5500-burst-results/), including the Basalt probe and Flash-Next load rejection logs. The dual-replica Strata DSpark curve is in `turbo2_bench_results.json`; the earlier Strata no-draft/single-GPU curve was captured in the run output but not retained as standalone raw JSON, so those points have a weaker audit trail. Values in this report are point measurements with 128-token generations, not sustained-hour stability or long-context decode tests. No quality suite, vision prompt suite, image/video/audio generator, training workload, power measurement, cold-boot WoL trial, Strata IQ3_S production qualification, or Basalt-on-Fedora test was completed in this audit. Those gaps are explicit roadmap items, not inferred wins.
