#!/usr/bin/env python3
"""Generate a llama-quantize --tensor-type-file for a targeted requantization.

The served REAP model uses a per-block expert mixture that no upstream ftype
reproduces. llama-quantize copies a tensor's raw bytes when the target type
equals the source type, so naming every tensor explicitly makes the output
identical to the input except for the tensors we deliberately override.

The type of every tensor is read from the GGUF itself, using gguf-py, so the
file cannot drift from the model it is applied to. gguf-py is imported from
$GGUF_PY (default: the sibling gguf-py of the llama.cpp checkout).

usage: gen-requant-tensor-types.py <model.gguf> <out-file> <attention-type> <output-type>

attention-type: the type for attention/SSM/shared-expert weights, e.g. q4_k
output-type:    the type for the lm_head (output.weight), e.g. q4_k
"""
import os
import re
import sys

sys.path.insert(0, os.environ.get(
    "GGUF_PY", "/nas/Temp/repos/llama.cpp/gguf-py"))

from gguf import GGUFReader

# tensor suffixes that are re-quantized as a group
ATTENTION = (
    "attn_qkv", "attn_gate", "ssm_out", "attn_q", "attn_k", "attn_v",
    "attn_output", "ffn_gate_shexp", "ffn_up_shexp", "ffn_down_shexp",
)


def main() -> int:
    if len(sys.argv) != 5:
        sys.stderr.write(__doc__)
        return 2
    model, out_file, attn_type, output_type = sys.argv[1:5]

    reader = GGUFReader(model, "r")
    lines = []
    changed = 0
    for tensor in reader.tensors:
        name = tensor.name
        current = tensor.tensor_type.name.lower()
        match = re.search(r"(blk\.\d+\.)?([a-z0-9_]+)\.weight$", name)
        key = match.group(2) if match else ""
        if key in ATTENTION:
            target = attn_type
            changed += 1
        elif name == "output.weight":
            target = output_type
            changed += 1
        else:
            target = current
        # escape the dots so blk.4 does not also match blk.40
        lines.append(f"{re.escape(name)}={target}")

    with open(out_file, "w") as handle:
        handle.write("\n".join(lines) + "\n")
    sys.stdout.write(f"wrote {len(lines)} entries, {changed} changed\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
