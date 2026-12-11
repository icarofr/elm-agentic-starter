"""Stage budgets: measure, never gate (ADR 0017).

Records the wall time of each named stage to the git common directory, shared by
every worktree, never committed. Reporting compares the median of the last ten
runs against a fixed budget. It ALWAYS exits 0.

Why never exit non-zero: once the gate is enforced, its wall time becomes a
target, and the cheapest way to hit a target is to check less. A slow stage is a
defect to report, not a build to break.

Usage:
  python3 scripts/budget.py record <stage> <milliseconds>
  python3 scripts/budget.py report
"""

import json
import statistics
import subprocess
import sys


# `pre-commit` is not listed: the hook runs `scripts/check.sh`, which records
# itself under `check`. A second entry would have to be recorded separately and
# would measure the same wall time twice.
BUDGETS_MS = {
    "check": 2000,
    "verify": 30000,
}

SAMPLES = 10


def log_path():
    try:
        common = subprocess.run(
            ["git", "rev-parse", "--git-common-dir"],
            capture_output=True,
            text=True,
            check=True,
        ).stdout.strip()
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None
    return f"{common}/verify-times.log" if common else ".git/verify-times.log"


def record(stage, milliseconds):
    path = log_path()
    if path is None:
        return 0
    try:
        with open(path, "a") as handle:
            handle.write(json.dumps({"stage": stage, "ms": int(milliseconds)}) + "\n")
    except OSError:
        # Recording never fails a run.
        pass
    return 0


def read_samples():
    path = log_path()
    if path is None:
        return []
    try:
        with open(path) as handle:
            rows = [json.loads(line) for line in handle if line.strip()]
    except (OSError, json.JSONDecodeError):
        return []
    return rows


def read_budget(stage):
    return BUDGETS_MS.get(stage)


def report():
    samples = read_samples()
    stages = sorted({row["stage"] for row in samples} | set(BUDGETS_MS))
    over = []

    for stage in stages:
        times = [row["ms"] for row in samples if row["stage"] == stage][-SAMPLES:]
        budget = read_budget(stage)

        if budget is None:
            print(f"  {stage:<12} {len(times):>2} run(s)   no budget")
            continue
        if len(times) < SAMPLES:
            print(f"  {stage:<12} {len(times):>2} run(s)   unjudged (needs {SAMPLES})")
            continue

        median = int(statistics.median(times))
        mark = "PASS" if median <= budget else "OVER"
        if median > budget:
            over.append(stage)
        print(f"  {stage:<12} {len(times):>2} run(s)   median {median:>5}ms   budget {budget:>5}ms   {mark}")

    if over:
        print(f"RESULT: FAIL ({', '.join(over)} over budget)")
    else:
        print("RESULT: PASS")
    # Never a failure (ADR 0017).
    return 0


def main(argv):
    if len(argv) >= 3 and argv[0] == "record":
        return record(argv[1], argv[2])
    if argv[:1] == ["record"]:
        return 0
    return report()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
