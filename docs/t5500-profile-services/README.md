# T5500 profile services

These user-service units provide manually startable T5500 presets for Fedora's `Ultra`, `Turbo`, and `Lite` route names plus Inkling `Pro`. The catalog is machine-readable and contains no credentials. The actual API key remains in `/etc/t5500/llama-api-key` on the host.

## Units

| Unit | GPU/context layout | Port | Startup state |
|---|---|---:|---|
| `t5500-turbo-gpu0.service` | V100 0, 128K aggregate / 4 slots, no draft | 8180 | Disabled, manual start |
| `t5500-turbo-gpu1.service` | V100 1, 128K aggregate / 4 slots, no draft | 8181 | Disabled, manual start |
| `t5500-ultra-gpu0.service` | V100 0, exact Fedora IQ3_S target, 128K / 4 slots, no draft | 8182 | Disabled, manual start |
| `t5500-ultra-gpu1.service` | V100 1, exact Fedora IQ3_S target, 128K / 4 slots, no draft | 8183 | Disabled, manual start |
| `t5500-lite.service` | CPU, 128K aggregate / 4 slots | 8186 | Disabled, manual start |
| `strata-inkling-gpu0.service` | V100 0, Inkling SQ-10, 128K / 4 slots, vision on CPU, draft off | 8084 | Disabled, manual start |
| `strata-inkling-gpu1.service` | V100 1, Inkling SQ-10, 128K / 4 slots, vision on CPU, draft off | 8085 | Disabled, manual start |

Each GPU-bound unit uses `/usr/bin/flock` on the same per-GPU lock path. Turbo, Ultra and Pro therefore cannot accidentally load on top of each other on the same card. Lite does not take a GPU lease. The old root-level `t5500-llama.service` is a separate legacy unit; it must remain disabled while these units are in use because it does not participate in the profile locks.

## Installation

Copy the llama.cpp units and the two Strata units into `/home/mkinney/.config/systemd/user/`, then run:

```sh
systemctl --user daemon-reload
systemctl --user disable --now strata-inkling-gpu0.service strata-inkling-gpu1.service
```

Do not enable the profile units for boot. During a supervised session, start one or two units and verify health before routing traffic:

```sh
systemctl --user start t5500-turbo-gpu0.service t5500-turbo-gpu1.service
curl -fsS http://192.168.0.203:8180/health
curl -fsS http://192.168.0.203:8181/health
```

Replace Turbo with Ultra or Pro units as the workload needs. Stop a unit and verify the card is released before starting a different large profile on that GPU. Do not start Turbo, Ultra, or Pro on the same GPU together. The per-GPU `flock` makes a conflicting start fail immediately; the scheduler should treat that as busy rather than retrying in a loop.

The T5500 still reports a 0 RPM processor fan sensor. The services are intentionally manual-start only. On 2026-11-28, all seven units passed `systemd-analyze --user verify`; Turbo and Ultra started together on separate GPUs with the expected API identities, Pro and Lite passed health/model-ID checks, and all services were stopped with both GPUs back at 0 MiB. These smoke checks did not measure decode throughput. No queue-triggered power-on, unattended boot, or auto-shutdown controller is installed by these files.
