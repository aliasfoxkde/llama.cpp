#!/bin/bash
# Quality (intelligence) comparison across quantizations of the same model.
#
# usage: rtx5060ti-quality-bench.sh <label> <model.gguf> <port> [extra llama-server args...]
#
# Runs a fixed set of short, verifiable tasks at temperature 0 and reports the
# score per model. The point is to compare quants on answer correctness, not on
# speed: a quant that is 20% faster but wrong more often is not a win.
#
# Two kinds of task are graded:
#   - arithmetic/factual answers, matched with a regex against a ground truth
#     that this file computes rather than hard-codes, so the expected value
#     cannot drift from the arithmetic;
#   - code-generation answers, which are executed and checked against a
#     reference implementation.

set -u

LABEL="${1:?label required}"
MODEL="${2:?model path required}"
PORT="${3:?port required}"
shift 3

BIN="${LLAMA_SERVER_BIN:-/home/mkinney/Repos/llama.cpp/build/bin/llama-server}"
LOG_DIR="${BENCH_LOG_DIR:-/home/mkinney/bench/logs}"
CTX="${BENCH_CTX:-8192}"
NGL="${BENCH_NGL:-99}"
# An already-running endpoint can be probed instead of starting a server.
# This is how the deployed endpoint is measured: no second copy of the model
# on the GPU, and the answer comes from the path a client actually uses.
ENDPOINT="${QUALITY_ENDPOINT:-}"

mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/quality-$LABEL.log"

SPID=""
if [ -z "$ENDPOINT" ]; then
    "$BIN" -m "$MODEL" --host 127.0.0.1 --port "$PORT" --no-webui \
        -c "$CTX" -np 1 -ngl "$NGL" -fa on -t 16 --reasoning off "$@" > "$LOG" 2>&1 &
    SPID=$!

    for _ in $(seq 1 900); do
        if curl -s -m 2 "http://127.0.0.1:$PORT/health" | grep -q '"ok"'; then
            break
        fi
        if ! kill -0 "$SPID" 2>/dev/null; then
            echo "{\"label\": \"$LABEL\", \"error\": \"server died during load\"}"
            tail -10 "$LOG"
            exit 1
        fi
        sleep 1
    done
    ENDPOINT="http://127.0.0.1:$PORT"
fi

python3 - "$ENDPOINT" "$LABEL" <<'PY'
import json, re, sys, urllib.request

endpoint, label = sys.argv[1], sys.argv[2]


def num(value):
    """Pattern matching a numeric answer, without float formatting noise."""
    if isinstance(value, float) and value.is_integer():
        value = int(value)
    return r"\b" + re.escape(str(value)) + r"\b"


# Arithmetic and factual tasks. The expected value is computed here, not
# typed in, so a wrong constant cannot silently grade the model wrong.
TASKS = [
    ("mult", "What is 1729 multiplied by 37? Answer with only the number.",
     num(1729 * 37), str(1729 * 37)),
    ("mult2", "What is 1234 multiplied by 567? Answer with only the number.",
     num(1234 * 567), str(1234 * 567)),
    ("div", "How many minutes are there in 86400 seconds? Answer with only the number.",
     num(86400 // 60), str(86400 // 60)),
    ("percent", "What is 17 percent of 3500? Answer with only the number.",
     num(0.17 * 3500), "595"),
    ("pow", "What is 2 to the power of 10? Answer with only the number.",
     num(2 ** 10), str(2 ** 10)),
    ("pow2", "What is 2 to the power of 20? Answer with only the number.",
     num(2 ** 20), str(2 ** 20)),
    ("square", "What is 17 squared? Answer with only the number.", num(17 ** 2), str(17 ** 2)),
    ("factorial", "What is 5 factorial (5 x 4 x 3 x 2 x 1)? Answer with only the number.",
     num(120), "120"),
    ("gcd", "What is the greatest common divisor of 12 and 18? Answer with only the number.",
     num(6), "6"),
    ("lcm", "What is the least common multiple of 4 and 6? Answer with only the number.",
     num(12), "12"),
    ("train", "A train travels at 60 km/h for 2.5 hours. How many kilometres does it travel? Answer with only the number.",
     num(150), "150"),
    ("speed", "A car travels 120 km in 2 hours. What is its average speed in km/h? Answer with only the number.",
     num(60), "60"),
    ("unit-km", "Convert 3.5 kilometres to metres. Answer with only the number.", num(3500), "3500"),
    ("unit-kg", "Convert 2.5 kilograms to grams. Answer with only the number.", num(2500), "2500"),
    ("unit-c", "What is 100 degrees Celsius in degrees Fahrenheit? Answer with only the number.",
     num(212), "212"),
    ("unit-l", "How many millilitres are in 1 litre? Answer with only the number.", num(1000), "1000"),
    ("sequence", "What number comes next in this sequence: 2, 4, 8, 16, 32? Answer with only the number.",
     num(64), "64"),
    ("average", "What is the average of 4, 8, 12 and 16? Answer with only the number.", num(10), "10"),
    ("sort", "Sort these numbers in ascending order: 42, 7, 100, 13, 8. Answer with only the numbers separated by commas.",
     r"7\s*,\s*8\s*,\s*13\s*,\s*42\s*,\s*100", "7, 8, 13, 42, 100"),
    ("exact", "Reply with exactly this one word and nothing else: BANANA", r"\bBANANA\b", "BANANA"),
    ("capital-au", "What is the capital city of Australia? Answer with only the name.",
     r"\bcanberra\b", "Canberra"),
    ("capital-ca", "What is the capital city of Canada? Answer with only the name.",
     r"\bottawa\b", "Ottawa"),
    ("continents", "How many continents are there on Earth? Answer with only the number.",
     num(7), "7"),
    ("words", "How many words are in this sentence: the quick brown fox jumps over the lazy dog? Answer with only the number.",
     num(9), "9"),
    ("logic", "A bat and a ball cost 1.10 together. The bat costs 1.00 more than the ball. How much does the ball cost in dollars? Answer with only the number.",
     num("0.05"), "0.05"),
]

# Multi-digit arithmetic, generated rather than typed. These are the tasks that
# separate a coarse quant from a fine one: the products are long enough that
# the model has to carry more than one token of intermediate state, and the
# expected value is computed here, so the grading cannot be wrong.
for _a, _b in ((4721, 683), (8123, 4567), (9374, 285), (6543, 2178),
               (3141, 2718), (5897, 3461)):
    TASKS.append((
        "mult-%dx%d" % (_a, _b),
        "What is %d multiplied by %d? Answer with only the number." % (_a, _b),
        num(_a * _b),
        str(_a * _b),
    ))

for _n in (234, 567, 891, 1234):
    TASKS.append((
        "square-%d" % _n,
        "What is %d squared? Answer with only the number." % _n,
        num(_n * _n),
        str(_n * _n),
    ))

for _base, _exp in ((2, 15), (3, 7), (5, 5), (7, 4)):
    TASKS.append((
        "pow-%d^%d" % (_base, _exp),
        "What is %d to the power of %d? Answer with only the number." % (_base, _exp),
        num(_base ** _exp),
        str(_base ** _exp),
    ))

for _whole, _pct in ((4500, 23), (680, 15), (1250, 40), (3600, 7)):
    TASKS.append((
        "percent-%d-%d" % (_whole, _pct),
        "What is %d percent of %d? Answer with only the number." % (_pct, _whole),
        num(_whole * _pct / 100.0),
        str(int(_whole * _pct / 100)),
    ))

for _whole, _div in ((987654, 6), (456789, 3), (876543, 9), (654321, 7)):
    TASKS.append((
        "div-%d-%d" % (_whole, _div),
        "How many times does %d go into %d? Answer with only the number." % (_div, _whole),
        num(_whole // _div),
        str(_whole // _div),
    ))

# A pattern that does not match its own ground truth is a broken harness, not
# a wrong model answer. Fail loudly instead of grading the model wrong.
for _name, _prompt, _pattern, _truth in TASKS:
    if not re.search(_pattern, _truth, re.IGNORECASE):
        raise SystemExit(
            "quality harness is broken: pattern for %r does not match its own "
            "expected answer %r (pattern %r)" % (_name, _truth, _pattern)
        )

# Code tasks: the answer is executed and compared against a reference.
CODE_TASKS = [
    ("code-fib",
     "Write a Python function `fib(n)` that returns the nth Fibonacci number, "
     "where fib(0) = 0 and fib(1) = 1. Output only code.",
     "def fib(n):\n    a, b = 0, 1\n    for _ in range(n):\n        a, b = b, a + b\n    return a\n",
     [("fib(10)", 55), ("fib(20)", 6765)]),
    ("code-prime",
     "Write a Python function `is_prime(n)` that returns True if n is a prime "
     "number and False otherwise. Output only code.",
     "def is_prime(n):\n    if n < 2:\n        return False\n    for i in range(2, int(n ** 0.5) + 1):\n        if n % i == 0:\n            return False\n    return True\n",
     [("is_prime(97)", True), ("is_prime(1)", False), ("is_prime(7919)", True)]),
    ("code-digits",
     "Write a Python function `sum_digits(n)` that returns the sum of the digits "
     "of the integer n. Output only code.",
     "def sum_digits(n):\n    return sum(int(c) for c in str(abs(n)))\n",
     [("sum_digits(12345)", 15), ("sum_digits(-908)", 17)]),
    ("code-reverse",
     "Write a Python function `reverse_string(s)` that returns s reversed. "
     "Output only code.",
     "def reverse_string(s):\n    return s[::-1]\n",
     [("reverse_string('hello')", 'olleh')]),
    ("code-factorial",
     "Write a Python function `factorial(n)` that returns n factorial. Output only code.",
     "def factorial(n):\n    out = 1\n    for i in range(2, n + 1):\n        out *= i\n    return out\n",
     [("factorial(10)", 3628800)]),
]


def ask(prompt):
    payload = json.dumps({
        "messages": [{"role": "user", "content": prompt}],
        "temperature": 0.0,
        "max_tokens": 300,
    }).encode()
    req = urllib.request.Request(
        "%s/v1/chat/completions" % endpoint,
        data=payload,
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=900) as resp:
        d = json.loads(resp.read())
    return d["choices"][0]["message"].get("content") or ""


def extract_code(text):
    """Pull python source out of a code-fenced or bare answer."""
    text = text.strip()
    fenced = re.search(r"```(?:python)?\n(.*?)```", text, re.DOTALL)
    if fenced:
        return fenced.group(1)
    return text


results = []

for name, prompt, pattern, _truth in TASKS:
    try:
        answer = ask(prompt)
    except Exception as exc:
        answer = "ERROR: %s" % exc
    ok = bool(re.search(pattern, answer, re.IGNORECASE))
    results.append({"task": name, "ok": ok, "answer": answer[:120].replace("\n", " ")})

for name, prompt, reference, checks in CODE_TASKS:
    try:
        answer = ask(prompt)
    except Exception as exc:
        results.append({"task": name, "ok": False, "answer": "ERROR: %s" % exc})
        continue
    source = extract_code(answer)
    try:
        namespace = {}
        exec(source, namespace)  # noqa: S102 - the model wrote it; it is the artifact under test
        ok = True
        detail = ""
        for call, expected in checks:
            got = eval(call, namespace)  # noqa: S307
            if got != expected:
                ok = False
                detail += " %s->%r(want %r)" % (call, got, expected)
        results.append({"task": name, "ok": ok, "answer": (source[:100] + detail).replace("\n", " ")})
    except Exception as exc:
        results.append({"task": name, "ok": False, "answer": ("raised %s" % exc)[:120]})

passed = sum(1 for r in results if r["ok"])
print(json.dumps({
    "label": label,
    "score": "%d/%d" % (passed, len(results)),
    "passed": passed,
    "total": len(results),
    "results": results,
}))
PY

if [ -n "$SPID" ]; then
    kill "$SPID" 2>/dev/null
    wait "$SPID" 2>/dev/null
fi
exit 0
