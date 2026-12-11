# Ember Engine test on Fedora - 2026-12-11

Repo: https://github.com/Kryzern/ember-engine (v2.0.0, "Ember-4-35B-A3B" EXL3, commit 3e7a724)
Host: Fedora 44, RTX 5060 Ti 16GB (sm_120), CUDA toolkit 13.3, driver 615.71.09. Basalt was stopped to free the GPU.

## Linux build (upstream ships Windows .exe + .cmd builds)

The CUDA worker (src/qwen4/qwen4_worker.cu + .cuh headers) contains no Win32 APIs, and
ember_qwen4_serve.py launches it via subprocess.Popen - both portable. It builds on Fedora with:

    nvcc -std=c++20 -O3 --use_fast_math -gencode arch=compute_120a,code=sm_120a \
      src/qwen4/qwen4_worker.cu -o qwen4_worker

Required source patches (3 Windows path joins, "\\" -> "/"):
- src/qwen4/qwen4_loader.hpp:143 (shard headers), :287 (ngram table path)
- src/qwen4/qwen4_vision.cuh:278 (vision shards)
- src/qwen4/qwen4_engine.cuh:581 (ngram table fallback path)

Model: hf download Kryzern/Ember-4-35B-A3B (31 GiB on disk incl. 15 GiB ngram table).
Server: python3 ember_qwen4_serve.py --model ./Ember-4-35B-A3B --worker ./qwen4_worker
--max-context 131072 --port 19124. Loaded 127,679 tensors, 12.997 GiB VRAM, in 13.1 s. READY.

## Measured performance (same workloads/sampling as Basalt benches: temp 0.3, top_p 0.95, seed 42, effort none)

| Workload (1024 tok) | Ember GEN tok/s | Basalt best (same box) | Ember avg_acc |
|---|---:|---:|---:|
| count_struct | 252-258 | 402 | 2.66-2.71 |
| prose_essay | 214-216* | 143 | 2.28-2.34 |
| story_unstruct | 100-103* | 133 | 1.13-1.16 |
| code_unstruct | 102-111* | 196 | 1.15-1.26 |

*Ember prose/story/code output was degenerate (see Quality) - tok/s not meaningful there.
Long prompt (56k tok): prefill ~1,190 tok/s, decode 110 tok/s (Basalt: pp 7,369, decode 124 at 57k).
Concurrency: single worker locked in the Python bridge - 4 concurrent requests serialize
(agg 136 tok/s). VRAM 14,480 MiB used; host RAM ~24 GiB used (ngram table mapped).

## Quality: FAIL for unstructured data

- Counting output coherent ("item 42000, 42001, ...").
- Prose/story/code degenerate within the first tokens ("# KV cache:root 1. 1. 1 <CJK loop>...",
  "The Keeper of the 19thiQwenq19. ..."), identical under greedy (temp 0), temp 0.3+seed, and
 default sampling - sampler parameters appear not to change the path, and target
  acceptance is ~1.0 tok/round on prose (drafts almost always rejected) yet output still loops.
- Cannot distinguish from this box alone whether this is an upstream Ember-4 EXL3/template
  defect or a Linux-build artifact (sm_120a cubin on sm_120 hardware, serve.py template).
  Either way it is not usable as a Basalt replacement here without upstream fixes.

## Verdict

Builds and serves on Linux with trivial patches, but on RTX 5060 Ti it is slower than Basalt
on every comparable metric (count 256 vs 402; long prefill ~1.2k vs 7.4k tok/s), single-stream
only, and unstructured output quality is broken as built/tested. Not adopted. Raw log:
../ember-engine/ember-bench.log, ember-serve.log (in ~/ember-engine/).
