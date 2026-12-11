# Basalt tuning work - 2026-12-10/11 (Fedora, RTX 5060 Ti 16GB)

Index of this workdir. Raw logs live beside the docs; downloads/ and __pycache__ are gitignored.

- RESULTS-2026-12-11.md - main report: DMTP spec 5-12, dflash2 spec 5-12, KV int8/nvfp4,
  max-running/threads, checkpoint pool, decode-timing//slots audit, real-world + long-prompt
  KV test, optimization batch (ple-ram, residency, kv-resident, MR geometry, conversation
  cache), system A/B, BIOS findings, final applied defaults.
- EMBER-TEST.md - Kryzern/ember-engine Linux build + bench + quality verdict (not adopted).
- BENCH.md / AUDIT.md / PLAN.md - the 2026-12-10 0.7.2 upgrade audit and earlier benches.
- scripts/ - bench drivers (70-concurrency-bench.py, 71-sweep-driver.sh, 72-matrix-driver.sh).
- *-results.txt - raw sweep outputs this session (dmtp, kv, maxrun, checkpoint, threads,
  dflash-spec, realworld, long2, opt, sys, probe; .v072 copies are the 0.7.2 runs).
- *-driver.sh, opt.py, realworld.py, long2.py, convtest.py, probe.py - this session drivers.
- config/qwen4-v072-proposed.json - earlier proposed config; backups/ - config snapshots.

Final prod config (~/.config/basalt/qwen4-v071-optimized.json on the Fedora host):
Basalt 0.7.3, dflash2, spec=8, kv=int8, checkpoint-pool-mib=512, max-running=4,
ple-io=direct, reasoning-effort=high, conversation-cache-mib=4096. See RESULTS Addendum 3
for BIOS guidance (enable XMP; leave power limits alone).
