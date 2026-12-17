# Run matrix

All measured configs use one local endpoint on port 8090, one model at a time, a 131072-token context, direct PLE reads, fixed sampling, and saved raw JSONL. Record the Basalt version, model SHA-256, KV, drafter/spec, max-running, and reasoning effort with each label.

1. Current Swift service settings (capture before stopping): Swift pack, Basalt 0.7.3, int8 KV, DFlash2 spec 8, max-running 4, xhigh reasoning. This is a reference for today's experience, not a controlled quality comparison.
2. Swift controlled: same pack on the staged Basalt binary, int8 KV, DFlash2 spec 6, max-running 1, xhigh. Run quality at both `--reasoning-effort none` and `xhigh`; speed at c=1,2,4 with max-running 1, then again with max-running 4.
3. Stock 1207 MTP pack: same settings as Swift controlled. Compare outputs and token counts. The updated stock pack changes MTP weights dated Dec 7; its other tensors match the previous pack.
4. Stock KV A/B: int8 versus nvfp4, with DFlash2/spec 6, max-running 1. Repeat the aggregate c=4 measurement with max-running 4. Track startup memory, speed, and any visible quality change separately.
5. Stock drafter A/B: DFlash2 versus DMTP, both at the same spec value supported by both, with int8 KV and max-running 1. Compare the old stock pack already on the host against the refreshed Dec 7 pack under DMTP to isolate the updated MTP weights. Include the previous experimental DMTP pack as a separate legacy reference only if the current engine accepts it.
6. STQ 2.500 bpw pack: same engine and context where it fits; test single request and c=4 aggregate. Compare its prompt suite against stock, retaining the same prompts and reasoning effort.
7. Unbound table check: compare IQ4_NL and Q8_0 packs only against each other with matching settings. Since Unbound is a separate fine-tune, do not attribute its quality difference solely to table precision.

Score the saved prompt outputs for correctness, instruction compliance, and code/tool quality. Compare completion tokens on the same task for token efficiency and overthinking. Repeated-line and repeated-8-gram counts flag likely loops for review; they are not a full repetition detector. Include finish reason so truncation does not masquerade as a short efficient answer.

The first storage pass does not stage a BF16 PLE table. The official stock pack has IQ4_NL and the Unbound release offers IQ4_NL and Q8_0. A separate BF16 table would need a compatible pack/loader path and about 20 GiB more than its quantized table; establish that path before spending more disk or changing production.
