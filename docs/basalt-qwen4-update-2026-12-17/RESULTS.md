# Basalt Qwen4 update and measurements

Date: 2026-12-17

## Current service

- Basalt 0.8.0 is running with the existing Swift Qwen4 pack and the prior production configuration values.
- The service reports the model loaded at 131072 context with eight slots. The proxy is active and points to the Basalt API.
- A short request through the proxy returned the expected response.
- The 0.7.3 unit and original config remain available for rollback. The active unit uses the 0.8.0 install and `~/.config/basalt/qwen4-v080-swift.json`.

The 11:54 SIGTERM in the old service journal was produced by the maintenance stop while requests were still in flight. The stop failed those requests. It does not show that Fedora killed Basalt spontaneously. The engine also reported low free elastic-KV buffers while reading a large prompt; this remains a capacity risk under heavy concurrency and should be addressed by a controlled `max-running`/batch-size sweep.

## Standard speed suite

Basalt's fixed `conv`, `struct`, `prose`, `grammar`, and 16K prefill suite. Rows with three repetitions are the comparable results. The Swift 0.7.3 live-settings row is a reference only because it uses a different concurrency/spec configuration.

| Pack and engine | KV | conv t/s | struct t/s | prose t/s | grammar t/s | Prefill t/s |
|---|---:|---:|---:|---:|---:|---:|
| Swift, 0.7.3 controlled | int8 | 155 +/- 26 | 399 +/- 20 | 137 +/- 4 | 154 +/- 7 | 8329 +/- 3465 |
| Refreshed stock, 0.7.3 controlled | int8 | 146 +/- 3 | 383 +/- 17 | 117 +/- 4 | 153 +/- 12 | 8250 +/- 3556 |
| Swift, 0.8.0 controlled | int8 | 182 +/- 4 | 436 +/- 3 | 151 +/- 6 | 183 +/- 9 | 8667 +/- 2951 |
| Refreshed stock, 0.8.0 controlled | int8 | 193 +/- 16 | 440 +/- 11 | 154 +/- 6 | 202 +/- 28 | 8562 +/- 3089 |
| Refreshed stock, 0.8.0 controlled | nvfp4 | 194 +/- 14 | 443 +/- 6 | 159 +/- 6 | 185 +/- 18 | 9220 +/- 3436 |

At these settings, NVFP4 KV was close to int8 KV for decode throughput. The standard suite does not establish aggregate throughput; it needs the planned 1/2/4 request concurrency sweep. Prefill variance is high, so the overlapping ranges should not be over-read.

The 0.8.0 Swift result is about 18% faster in conversation and 9% faster in structured output than the 0.7.3 controlled result, with higher measured prose and grammar throughput. Draft acceptance and test output lengths also changed, so this is an engine-version observation rather than a quality comparison.

## Incomplete runs and limits

- DMTP on the refreshed official stock pack is unsupported: the pack has no `dmtp` section.
- The separate experimental DMTP pack did not complete a valid A/B. Its 0.8.0 attempt was made after the production engine was started and failed to allocate dense int8 projections. The attempted 0.7.3 binary path was absent.
- The STQ 2.500 bpw run likewise failed to allocate dense int8 projections while the production engine occupied the GPU. It needs an isolated run after a queue drain.
- No Unbound IQ4_NL vs Q8_0 run, API quality suite, loop/overthinking review, or Basalt community benchmark row was completed. Those results must not be inferred from the speed suite.
- The local `basalt-bench --community` command writes community-format records; it does not upload them. No public submission was made.
- No full-BF16 PLE table pack or documented split-table loader path was available. The staged Unbound IQ4_NL and Q8_0 variants are the available precision comparison. Do not call them a BF16 test.

## Quantization and pack audit

- The official stock pack routes expert weights through NVFP4, stores dense/output tensors in int8, and stores the PLE/Engram table as IQ4_NL. Its expert activations remain 16-bit. Basalt exposes no supported switch to rewrite activations to 4-bit; the model card reports a quality cost for that experiment.
- The official December 7 refresh updates MTP weights. It does not add a DMTP section.
- Basalt 0.8.0 documents `nvfp4` as the KV setting; the old `q4_0` alias was removed. The fixed speed runs show little single-request decode difference versus int8 KV. The expected gain is capacity under concurrency, still unmeasured here.
- PLE remains part of the `.basalt` pack. `ple-io` selects direct SSD reads or RAM residency; it does not select a separate external table file.
- STQ's smaller pack is intended for an 8 GB VRAM tier. This host has a 16 GB RTX 5060 Ti, so its aggregate-throughput advantage must be measured rather than assumed.

## Storage actions

- Removed the unused 185 GB GLM-5.3 Flash Hugging Face cache from the Fedora home cache. The user had specifically authorized removal of the stale GLM cache; no GLM-5.2 pack was found.
- Removed two Hugging Face model cache entries last accessed several months ago (Qwen3.6 AWQ, 25 GB; Gemma 4 NVFP4, 18.8 GB) from the local 16 TB HDD cache mounted at `/nas/Temp/platform-cache`. Hugging Face reported 43.8 GB freed there; it was not Fedora NVMe space. The separate network workspace is an SSHFS mount nested under `/nas/Temp/repos/GitForge/workspaces`.
- Cleared 6.6 GB of pip download cache and 250 MB of Fedora repository metadata. The NVMe free-space change was delayed by filesystem accounting.
- Removed a 35 GB stale GitForge Rust build target from a November candidate checkout, retaining its source tree. No process had files open under that candidate target.
- Archived GPT-OSS-120B to the local 16 TB HDD at `/nas/archive/fedora-models-2026-12-17/`; verified the copy before deleting the NVMe source. Other inactive models and stale build/browser caches were removed.
- Archived 38 Amortyx scratch worktrees and old logs on `/nas/archive/`; retained the dirty live worktree at `~/worktrees/amortyx-live-check` without modifying it.
- Moved root scripts, notes, logs, patches, downloads, and configs into their named directories or the archive. Removed stale handoff-watcher directories from `~/.cache` and `/tmp`.
- Removed user-owned rebuildable caches and targets. Some root-owned Cargo/DFDP target files remain because user privileges cannot remove them.
- The local Seagate HDD is mounted at `/nas` (`/dev/sda1`); the separate network NAS is only the nested SSHFS workspace under `/nas/Temp/repos/GitForge/workspaces`.

## Raw artifacts

Raw benchmark logs are in [`results/basalt-qwen4-2026-12-17/`](../../../results/basalt-qwen4-2026-12-17/). The setup scripts and full planned matrix remain in this directory.

## Sources

- [Official Qwen4-35B-A3B Basalt model card](https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt)
- [Basalt Qwen4 model documentation](https://github.com/jesdga95/basalt/blob/main/docs/models/qwen4-35b-a3b.md)
- [Basalt 0.8.0 changelog](https://github.com/jesdga95/basalt/blob/main/docs/changelog/0.8.0.md)
- [STQ Basalt model card](https://huggingface.co/florian862-art/Qwen4-35B-A3B-STQ-Basalt)
- [Unbound Basalt model card](https://huggingface.co/nokeepai/Qwen4-35B-A3B-Unbound-Basalt)
