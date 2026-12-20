#!/usr/bin/env python3
"""Point the deployed llama-proxy at the requantized Turbo model.

The proxy resolves a requested alias against the model path the *live*
llama-server reports, so when the served file changes the alias table has to
follow it, otherwise every request that names the alias is rejected with 409
model_mismatch.

usage: patch-proxy-turbo-requant.py <proxy-path> <old-model-path> <new-model-path>
"""
import json
import sys

if len(sys.argv) != 4:
    raise SystemExit(
        "usage: patch-proxy-turbo-requant.py <proxy-path> <old-model-path> <new-model-path>"
    )

path, old_model, new_model = sys.argv[1:]

OLD_ALIAS = f'"Turbo": {json.dumps(old_model)}'
NEW_ALIAS = f'"Turbo": {json.dumps(new_model)}'

# MODEL_BACKEND["Turbo"]: the context and draft budget the drop-in uses.
OLD_BACKEND = '''    "Turbo": {
        "ctx": 131072,
        "slots": 1,
        "spec": ["--spec-type", "draft-mtp", "--spec-draft-n-max", "1",
                 "--spec-draft-ngl", "auto"],
    },'''
NEW_BACKEND = '''    "Turbo": {
        "ctx": 147456,
        "slots": 1,
        "spec": ["--spec-type", "draft-mtp", "--spec-draft-n-max", "3",
                 "--spec-draft-ngl", "auto"],
    },'''

OLD_META = '''    "Turbo": {
        "description": "Qwen3.6-35B-A3B MoE + REAP + MTP - 128K single-request context, vision enabled",
        "quantization": "Q3_K_XL REAP-MTP",
        "ctx": 131072,'''
NEW_META = '''    "Turbo": {
        "description": "Qwen3.6-35B-A3B MoE + REAP + MTP - 144K single-request context, vision enabled",
        "quantization": "Q3_K_XL REAP-MTP, Q4_K attention/SSM/shared-expert and lm_head",
        "ctx": 147456,'''

OLD_DETAILS = '"details": "Qwen3.6-35B-A3B UD REAP quantization, native MTP nextn head (n-max 1), Q4 K/V cache, CPU-hosted F16 vision projector",'
NEW_DETAILS = '"details": "Qwen3.6-35B-A3B UD REAP quantization requantized to Q4_K for attention/SSM/shared-expert and lm_head, native MTP nextn head (n-max 3), Q4 K/V cache, CPU-hosted F16 vision projector",'

OLD_VRAM = '"vram": "~13.4GB",'
NEW_VRAM = '"vram": "~13.7GB",'

REPLACEMENTS = [
    (OLD_ALIAS, NEW_ALIAS),
    (OLD_BACKEND, NEW_BACKEND),
    (OLD_META, NEW_META),
    (OLD_DETAILS, NEW_DETAILS),
    (OLD_VRAM, NEW_VRAM),
]

with open(path) as handle:
    text = handle.read()

for old, new in REPLACEMENTS:
    if old not in text:
        raise SystemExit(f"proxy patch failed: pattern not found:\n{old[:120]}")
    text = text.replace(old, new, 1)

with open(path, "w") as handle:
    handle.write(text)
sys.stdout.write(f"patched {path}\n")
