# T5500 raw benchmark artifacts

The decision tables and test conditions are in [the audit](../T5500-BURST-COMPUTE-AUDIT-2026-11-27.md). JSON files preserve per-concurrency generated tokens/s, request latency, TTFT and error fields where the harness collected them.

## Primary decision data

| Files | Profile |
|---|---|
| `qwen36-t5500-gpu0-p4-mtp3-results.json`, `qwen36-t5500-gpu1-p4-mtp3-results.json`, `qwen36-t5500-dual-p4-mtp3-results.json` | Exact Qwen3.6-35B-A3B Turbo target, one replica per selected V100; target/draft MTP3, Q4_0 cache, 128K context, p4 |
| `qwen36-t5500-gpu0-p4-nodraft-results.json`, `qwen36-t5500-gpu1-p4-nodraft-results.json`, `qwen36-t5500-dual-p4-nodraft-results.json` | Same target, no speculative draft, one/two replicas, p4 |
| `qwen36-t5500-gpu0-p4-dflash2-results.json`, `qwen36-t5500-dual-p4-dflash2-results.json` | Same target with DFlash2 Q4_K_M draft at n-max 4, one/two replicas, p4 |
| `qwen-llama-iq3-base-p4-results.json`, `qwen-llama-iq3-base-dualp4-results.json` | Qwen3.8-27B IQ3_XXS, no draft, one or two full replicas, p4 |
| `qwen-llama-iq3-base-p16-results.json`, `qwen-llama-iq3-base-dualp16-results.json` | Same target/no-draft, p16; concurrency through C16 |
| `qwen-llama-mtp-p4-results.json`, `qwen-llama-mtp-dualp4-results.json` | Qwen3.8-27B IQ3_XXS with MTP, p4, one or two full replicas |
| `mtp-nmax-sweep-results.json` | Fresh Qwen3.8-27B MTP n-max 1..8 spot sweep; only n-max 1 and 2 completed C1/C8 measurements |
| `qwen-llama-dflash-results.json` | Qwen3.8-27B IQ3_XXS with DFlash2 |
| `qwen-llama-dflash-iq2-p2-results.json`, `qwen-llama-dflash-iq2-dualp2-results.json` | IQ2_S with DFlash2, p2; one/two replicas |
| `qwen38-iq3s-gpu0-no-draft-results.json` | IQ3_S-MTP file loaded as target with speculative draft off, GPU0 pinned, p4 |
| `qwen38-q3kxl-gpu0-p4-results.json` | Qwen3.8-27B UD-Q3_K_XL, one V100, auto-fit, p4; C1-C6 plateau |
| `turbo2_bench_results.json` | Inkling SQ-10 / Strata, two replicas, DSpark on, C1..C9 |

## Load failures and exclusions

- `qwen38-flashnext-llama-load-failure.log`: llama.cpp model-layout error on the local Flash-Next GSQ-RCO GGUF.
- `basalt-probe-v0.5.7.txt`: Basalt refuses the T5500 V100 architecture before inference.
- `qwen38-iq3s-gpu0-fit-mtp3.log`: MTP3 model load succeeded using auto-fit, but its first request was still processing after more than two minutes, with prompt progress stalled. The run was interrupted before the client's 180-second timeout. It is not a throughput result.

Other `qwen-llama-*-results.json` files are earlier exploratory sweeps with launch metadata less complete than the primary decision data. They are retained for traceability and should not be combined across differing slot counts, quant files, draft modes or launch profiles.
