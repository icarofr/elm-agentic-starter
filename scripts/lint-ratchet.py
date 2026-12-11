"""Per-(file, rule) lint ratchet for elm-review.

Model: cookout's `scripts/lint-ratchet.ts` + `lint-baseline.json`. A single global
ceiling is gameable: a new violation in one file can be paid for by deleting a
comment in another. Keyed on `"<file> <rule>"`, a violation can only be fixed
where it is.

The baseline may only shrink. Every count in the working tree must be a subset of
the baseline, with no count higher than its recorded value, and no key the
baseline does not have.

Usage:
  python3 scripts/lint-ratchet.py --write   # rewrite the baseline from current state
  python3 scripts/lint-ratchet.py           # check; exit 1 on any raise or new key
  python3 scripts/lint-ratchet.py --base=origin/main
"""

import json
import re
import subprocess
import sys


BASELINE = "review/lint-baseline.json"


def review_report():
    """Run elm-review over the application and return counts of
    (path, rule) -> number of findings.

    Deliberately excludes `canary/`: those violations are intentional, and a
    ratchet over deliberate violations would only track the canary's size. The
    canary's job is gate check 3 (does the rule fire), not this.
    """
    counts = {}

    result = subprocess.run(
        ["npx", "elm-review", "--config", "review", "--report", "json"],
        capture_output=True,
        text=True,
    )
    # elm-review exits non-zero when it finds errors. A parse failure is the real
    # failure; the exit code is not.
    try:
        report = json.loads(result.stdout)
    except json.JSONDecodeError:
        print("lint-ratchet: could not parse the elm-review report", file=sys.stderr)
        print(f"  exit={result.returncode}", file=sys.stderr)
        print(f"  {result.stderr[:400]}", file=sys.stderr)
        raise SystemExit(2)

    for entry in report.get("errors", []):
        for finding in entry.get("errors", []):
            key = f"{entry['path']} {finding['rule']}"
            counts[key] = counts.get(key, 0) + 1

    return dict(sorted(counts.items()))


def read_baseline():
    try:
        return json.load(open(BASELINE))
    except FileNotFoundError:
        return None


def baseline_at(ref):
    """The baseline as committed at `ref`, or None if it is not readable.

    Without this, the baseline file is the one thing the ratchet cannot police:
    raising a count in it would look exactly like a legal shrink the next time
    the tree is checked. Cookout closes the same hole by comparing against
    `lint-baseline.json` at the base ref, and so does this.
    """
    try:
        shown = subprocess.run(
            ["git", "show", f"{ref}:{BASELINE}"],
            capture_output=True,
            text=True,
        )
    except FileNotFoundError:
        return None
    if shown.returncode != 0:
        return None
    try:
        return json.loads(shown.stdout)
    except json.JSONDecodeError:
        return None


def rules_on(ref):
    """The rule ids `ReviewConfig` actually enabled at `ref`.

    Reads the `config` list, not `requiredRuleIds`: the latter names only the
    factory rules the registry owns, and a vendored rule such as
    `NoUnused.Variables` is on without appearing there. Using the narrower list
    would classify every vendored rule as "newly adopted" and let a real
    loosening through.
    """
    try:
        shown = subprocess.run(
            ["git", "show", f"{ref}:review/src/ReviewConfig.elm"],
            capture_output=True,
            text=True,
        )
    except FileNotFoundError:
        return set()
    if shown.returncode != 0:
        return set()
    block = re.search(r"\nconfig\s*:\s*List Rule\nconfig\s*=\s*(.*?)\n\n", shown.stdout, re.S)
    if block is None:
        return set()
    return set(re.findall(r"\b([A-Z][A-Za-z0-9_]*\.[A-Za-z0-9_]+)(?:\.rule)?", block.group(1)))


def main(argv):
    writing = "--write" in argv
    counts = review_report()

    if writing:
        with open(BASELINE, "w") as handle:
            json.dump(counts, handle, indent=2)
            handle.write("\n")
        print(f"OK wrote {BASELINE}: {len(counts)} key(s)")
        return 0

    baseline = read_baseline()
    if baseline is None:
        print(
            f"FAIL {BASELINE} is missing. Restore it from git; it is never deleted.",
            file=sys.stderr,
        )
        return 1

    # A key present now and absent from the baseline is a new violation.
    # A key whose count rose above the baseline is a raised violation.
    # A key absent now is fine: that is the ratchet working.
    problems = []
    for key, count in counts.items():
        allowed = baseline.get(key, 0)
        if count > allowed:
            problems.append(f"{key}: {count} (baseline allows {allowed})")

    # The baseline file must not be raised behind the reviewer's back: a count
    # that grows between one commit and the next, for a rule that was already
    # on, is a loosening wearing a shrink's clothes.
    #
    # The guard is keyed on the *rule set*, not the file alone. A count for a
    # rule the base ref did not run at all is an adoption, the one legitimate
    # way the baseline grows (ADR 0015). Without that distinction --write could
    # never record anything, making adoption impossible and leaving the ratchet
    # with no job.
    base = None
    for arg in argv:
        if arg.startswith("--base="):
            base = arg[len("--base="):]
    if base is None:
        for candidate in ("origin/main", "main", "HEAD"):
            if baseline_at(candidate) is not None:
                base = candidate
                break
    if base is not None:
        committed = baseline_at(base)
        if committed is not None:
            rules_then = rules_on(base)
            for key, count in baseline.items():
                allowed = committed.get(key, 0)
                if count <= allowed:
                    continue
                rule = key.rsplit(" ", 1)[-1]
                if rule in rules_then:
                    problems.append(
                        f"{BASELINE} raises {key} to {count} over {base} "
                        f"(allows {allowed}); fix the code instead"
                    )

    if problems:
        print("FAIL the lint baseline grew. Fix the code, do not raise the baseline:", file=sys.stderr)
        for problem in problems:
            print(f"  {problem}", file=sys.stderr)
        return 1

    # Report what shrank, so the ratchet's progress is visible rather than silent.
    shrunk = [key for key in baseline if key not in counts]
    if shrunk:
        print(f"OK {len(shrunk)} key(s) cleaned; run --write to lock the shrink in")
    print(f"OK no violation grew ({len(counts)} key(s) against a {len(baseline)} baseline)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
