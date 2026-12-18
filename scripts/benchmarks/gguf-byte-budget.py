#!/usr/bin/env python3
"""Compute the per-token decode byte budget of a GGUF, by tensor category.

Decode on this workload is memory-bandwidth bound: every token re-reads the
attention/SSM/shared-expert weights, the lm_head, and the *active* experts of
every layer. This script says how many bytes each of those contributes, so a
requantization decision can be made on bytes rather than on guesswork.

usage: gguf-byte-budget.py <model.gguf> [--experts N --active K]

The gguf-py reader is imported from $GGUF_PY (default: the sibling gguf-py of
the llama.cpp checkout) so the script needs no third-party install.
"""
import json
import os
import sys
from collections import defaultdict

sys.path.insert(0, os.environ.get(
    "GGUF_PY", "/nas/Temp/repos/llama.cpp/gguf-py"))

from gguf import GGUFReader
from gguf.constants import GGMLQuantizationType

# bytes per block and per block row for the types this model uses
BLOCK_BYTES = {
    GGMLQuantizationType.F32: (1, 4),
    GGMLQuantizationType.F16: (1, 2),
    GGMLQuantizationType.BF16: (1, 2),
    GGMLQuantizationType.Q8_K: (256, 292),
    GGMLQuantizationType.IQ4_NL: (32, 18),
    GGMLQuantizationType.IQ2_XXS: (256, 66),
    GGMLQuantizationType.IQ2_XS: (256, 74),
    GGMLQuantizationType.IQ2_S: (256, 82),
    GGMLQuantizationType.IQ1_M: (256, 56),
    GGMLQuantizationType.Q8_0: (32, 34),
    GGMLQuantizationType.Q4_0: (32, 18),
    GGMLQuantizationType.Q4_1: (32, 20),
    GGMLQuantizationType.Q5_0: (32, 22),
    GGMLQuantizationType.Q5_1: (32, 24),
    GGMLQuantizationType.Q6_K: (256, 210),
    GGMLQuantizationType.Q4_K: (256, 144),
    GGMLQuantizationType.Q5_K: (256, 176),
    GGMLQuantizationType.Q3_K: (256, 110),
    GGMLQuantizationType.Q2_K: (256, 84),
    GGMLQuantizationType.IQ4_XS: (256, 136),
    GGMLQuantizationType.IQ3_XXS: (256, 66),
    GGMLQuantizationType.IQ3_S: (256, 110),
}


def tensor_bytes(tensor):
    ttype = tensor.tensor_type
    if ttype not in BLOCK_BYTES:
        raise SystemExit(f"unhandled type {ttype}")
    block, block_bytes = BLOCK_BYTES[ttype]
    n_dims = len(tensor.shape)
    ne = list(tensor.shape)
    n_elements = 1
    for d in ne:
        n_elements *= int(d)
    n_rows = 1
    if n_dims >= 2:
        n_rows = n_elements // int(ne[0])
    per_row = n_elements // n_rows if n_rows else n_elements
    n_blocks = (per_row + block - 1) // block
    return n_rows * n_blocks * block_bytes


def category(name):
    if "ffn_gate_exps" in name or "ffn_down_exps" in name or "ffn_up_exps" in name:
        return "experts"
    if name == "output.weight":
        return "lm_head"
    if "token_embd" in name:
        return "token_embd"
    if "shexp" in name:
        return "shared_expert"
    if "attn" in name:
        return "attention"
    if "ssm" in name or "conv1d" in name:
        return "ssm"
    return "other"


def main(argv):
    path = argv[1]
    n_expert = 192
    n_active = 8
    args = argv[2:]
    for i, a in enumerate(args):
        if a == "--experts":
            n_expert = int(args[i + 1])
        elif a == "--active":
            n_active = int(args[i + 1])

    reader = GGUFReader(path, "r")
    groups = defaultdict(lambda: {"bytes": 0, "count": 0, "types": defaultdict(int)})
    for tensor in reader.tensors:
        cat = category(tensor.name)
        size = tensor_bytes(tensor)
        groups[cat]["bytes"] += size
        groups[cat]["count"] += 1
        groups[cat]["types"][str(tensor.tensor_type).split(".")[-1]] += size

    # bytes touched per generated token: everything except the experts is read
    # in full; the experts are read for the active ones only.
    per_token = 0
    for cat, info in groups.items():
        if cat == "experts":
            share = info["bytes"] * n_active / n_expert
        elif cat == "token_embd":
            share = 0.0  # only the row of the current token is read
        else:
            share = info["bytes"]
        info["bytes_per_token"] = share
        per_token += share
        info["types"] = {k: round(v / 1048576.0, 1) for k, v in
                         sorted(info["types"].items(), key=lambda kv: -kv[1])}

    out = {
        "model": os.path.basename(path),
        "file_gib": round(sum(g["bytes"] for g in groups.values()) / 1073741824.0, 2),
        "bytes_per_token_mib": round(per_token / 1048576.0, 1),
        "groups": {
            cat: {
                "file_mib": round(info["bytes"] / 1048576.0, 1),
                "per_token_mib": round(info["bytes_per_token"] / 1048576.0, 1),
                "tensors": info["count"],
                "by_type_mib": info["types"],
            }
            for cat, info in sorted(groups.items())
        },
    }
    sys.stdout.write(json.dumps(out, indent=2) + "\n")


if __name__ == "__main__":
    main(sys.argv)
