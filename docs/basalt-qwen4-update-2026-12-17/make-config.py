#!/usr/bin/env python3
"""Write an isolated one-model Basalt test config without touching systemd config."""

import argparse
import json
import os
from pathlib import Path


ap = argparse.ArgumentParser()
ap.add_argument("--model", required=True)
ap.add_argument("--kv", choices=["int8", "nvfp4"], default="int8")
ap.add_argument("--drafter", choices=["dflash2", "dmtp", "mtp"], default="dflash2")
ap.add_argument("--spec", type=int, default=6)
ap.add_argument("--max-running", type=int, default=1)
ap.add_argument("--context", type=int, default=131072)
ap.add_argument("--port", type=int, default=8090)
ap.add_argument("--output", required=True)
args = ap.parse_args()

config = {
    "version": 2,
    "server": {"host": "127.0.0.1", "port": args.port},
    "engine": {
        "max-context": args.context,
        "spec": args.spec,
        "drafter": args.drafter,
        "vram-reserve-mib": 700,
        "resident-budget-gib": 9.5,
        "ple-io": "direct",
        "checkpoint-pool-mib": 512,
        "ram-reserve-mib": 2048,
    },
    "models": [{
        "alias": "Turbo",
        "model": os.path.expanduser(args.model),
        "gpu": "0",
        "max-context": args.context,
        "max-running": args.max_running,
        "kv": args.kv,
        "vision": "dynamic",
        "temperature": 0,
        "top-p": 0.95,
        "top-k": 64,
        "min-p": 0.01,
        "seed": 42,
        "presence-penalty": 0,
        "reasoning-effort": "xhigh",
        "reasoning-budget-tokens": 16384,
    }],
}

path = Path(args.output).expanduser()
path.parent.mkdir(parents=True, exist_ok=True)
path.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
print(path)
