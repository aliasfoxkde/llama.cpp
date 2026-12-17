# Basalt Qwen4 comparison

Prepared for the RTX 5060 Ti host at `192.168.0.202`. The service remains running while files are staged.

## Staged packs

- Stock NVFP4 pack refreshed from `jesdga/Qwen4-35B-A3B-Basalt` (MTP weights dated 2026-12-07).
- STQ 2.500 bpw pack for the requested compact-throughput test.
- Unbound v1.4 IQ4_NL and Q8_0 table packs. These are a separate fine-tune and only support an IQ4 vs Q8 table comparison within Unbound.
- The current Swift pack, stock pack, and experimental DMTP pack are already on the host.

The stock pack stores routed experts as NVFP4, dense projections and output head as int8, the PLE table as IQ4_NL, and token embeddings as Q8_0. Its generation path uses 16-bit expert activations; changing them to 4-bit is not a supported model-file option and the model card reports a measurable quality drop. Keep activation precision fixed unless a supported engine flag is found.

## Comparison procedure

Use one model at a time. Keep context, KV type, PLE I/O mode, reasoning settings, sampler, seed, draft mode, and concurrency fixed. First compare Swift and refreshed stock with the same Basalt binary and settings. Then isolate engine version, drafter, KV, and concurrency in separate A/B runs. Do not compare the current Swift service settings directly against stock defaults: the live Swift service uses `spec=8`, DFlash2, int8 KV, four running slots, and `xhigh` reasoning.

For quality and behavior, run the same fixed prompts and retain the full outputs. `compare.py` records latency, prompt/output token counts, generation rate, repeated-line signals, and output text. Review correctness, tool behavior, excessive reasoning, and loops from the saved outputs; the script does not claim to score intelligence automatically.

`run-standard-bench.sh` runs Basalt's fixed decode/prefill suite with three repetitions. `run-community-bench.sh` writes a Basalt community-format benchmark row locally under `~/basalt-qwen4-next/community/`; it does not publish or push anything. The server API runner and direct engine benchmark both require the production service to be stopped, and the API runner also requires an empty proxy queue.

The Basalt pack keeps the PLE table inside the pack. There is no supported way in the documented pack interface to split it into a separately loaded table. The model card estimates about 11 GiB for the IQ4 table in the stock pack and about 20 GiB for BF16. PLE `direct` reads from SSD; `ram` loads the table and needs enough additional host memory. The Unbound Q8_0 pack is a useful intermediate precision check, not a BF16 test.

## Run

After starting the target model on the configured endpoint:

```sh
python3 docs/basalt-qwen4-update-2026-12-17/compare.py \
  --base http://127.0.0.1:8080 --model Turbo \
  --label stock-1207-int8kv-dflash2
```

The prepared host wrapper is safer for comparative runs because it checks that the production service is stopped and the proxy queue is empty, starts a transient test unit, runs both reasoning tiers and concurrency measurements, and captures the server log:

```sh
~/basalt-qwen4-next/harness/run-api-bench.sh \
  ~/basalt-qwen4-next/configs/stock-1207-controlled.json stock-1207-controlled
```

After the API runner exits, the direct engine benchmark can run with the corresponding options:

```sh
~/basalt-qwen4-next/harness/run-standard-bench.sh \
  stock-1207-int8-dflash2 \
  ~/basalt-qwen4-next/models/stock-1207/Qwen4-35B-A3B-NVFP4.basalt \
  int8 dflash2 6 1
```

Outputs are written under `results/basalt-qwen4-2026-12-17/` by default. Use a distinct label for every model/configuration. Do not change production service settings during an A/B run; use the dedicated test config and only schedule a service stop after staging, backups, and queue drain.

## Storage cleanup

The host's `~/Models` inventory contains no GLM-5.2 model. The largest model found is a 63 GB GPT-OSS-120B pack; it does not match the requested cleanup target and is left untouched. No model deletion is needed for the staged comparisons.
