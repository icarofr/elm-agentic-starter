"""ADR hygiene: numbering is unique, gapless, and indexed.

Cookout needs an `adr-numbers` CI job because two pull requests whose checks ran
side by side can both take the same number. This repo has the same risk and no
check, and the index is a second place to drift.

Three rules, all cheap:

  1. Every `docs/adr/NNNN-*.md` has a number that is 4 digits and unique.
  2. Numbers are consecutive from 0001. A gap means a file was deleted or
     renumbered; either is a lost record, since an ADR is append-only.
  3. `docs/adr/README.md` has exactly one row per ADR, and its link resolves.

Exit 1 on any violation.

Usage: python3 scripts/adr-hygiene.py
"""

import os
import re
import subprocess
import sys


DIRECTORY = "docs/adr"
INDEX = "docs/adr/README.md"
PATTERN = re.compile(r"^(\d{4})-[a-z0-9-]+\.md$")


def adr_files():
    if not os.path.isdir(DIRECTORY):
        return []
    return sorted(
        name for name in os.listdir(DIRECTORY) if name.endswith(".md") and name != "README.md"
    )


def append_only(problems):
    """Each past ADR may gain lines, never lose them.

    An ADR is a record of a decision made at a point in time. Editing its body
    rewrites history: a reader in six months sees the decision as it reads now
    and cannot tell it was ever different, which defeats the reason to write one
    down. Cookout enforces this with an append-only check and a dated note
    convention; this does the same in the smallest form that bites.

    Rule: against `HEAD`, an ADR that already exists may only have lines added.
    Deleting or changing a line fails. Superseding a decision means a NEW ADR
    plus an appended line in the old one saying so.

    Skips silently when there is no HEAD (a fresh checkout with one commit, or a
    copy with no git history); there is nothing to compare against.
    """
    try:
        staged = subprocess.run(
            ["git", "diff", "--name-status", "HEAD"],
            capture_output=True,
            text=True,
            check=False,
        )
    except FileNotFoundError:
        return
    if staged.returncode != 0:
        return

    for line in staged.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) < 2 or parts[0] != "M":
            continue
        path = parts[1]
        if not path.startswith("docs/adr/") or not path.endswith(".md"):
            continue
        if os.path.basename(path) == "README.md":
            continue

        diff = subprocess.run(
            ["git", "diff", "--unified=0", "HEAD", "--", path],
            capture_output=True,
            text=True,
            check=False,
        )
        if diff.returncode != 0:
            continue

        removed = [
            text
            for text in diff.stdout.splitlines()
            if text.startswith("-") and not text.startswith("---") and text[1:].strip()
        ]
        if removed:
            problems.append(
                f"{path} edits an existing ADR (removes {len(removed)} line(s)); "
                f"write a new ADR and append a dated 'Superseded by' line instead"
            )


def main():
    problems = []
    files = adr_files()

    if not files:
        print("FAIL docs/adr has no ADR files", file=sys.stderr)
        return 1
    seen = {}
    for name in files:
        match = PATTERN.match(name)
        if match is None:
            problems.append(f"{name} is not NNNN-kebab-case.md")
            continue
        number = match.group(1)
        if number in seen:
            problems.append(f"{name} and {seen[number]} both claim {number}")
        else:
            seen[number] = name

    # Consecutive from 0001: a gap is a deleted or renumbered record.
    if seen:
        numbers = sorted(int(number) for number in seen)
        for expected, actual in enumerate(numbers, start=1):
            if actual != expected:
                problems.append(
                    f"ADR numbers jump: {expected:04d} is missing (next is {actual:04d})"
                )
                break

    # The index has one row per ADR, and no row for a file that does not exist.
    if not os.path.exists(INDEX):
        problems.append(f"{INDEX} is missing")
    else:
        body = open(INDEX).read()
        linked = set(re.findall(r"\]\((\d{4}-[a-z0-9-]+\.md)\)", body))

        for name in files:
            if name not in linked:
                problems.append(f"{INDEX} has no row for {name}")

        for name in sorted(linked):
            if not os.path.exists(os.path.join(DIRECTORY, name)):
                problems.append(f"{INDEX} links to {name}, which does not exist")

        # A duplicate row means two people edited the table and neither noticed.
        for name in files:
            appearances = len(re.findall(rf"\]\({re.escape(name)}\)", body))
            if appearances > 1:
                problems.append(f"{INDEX} names {name} {appearances} times")

    append_only(problems)

    if problems:
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        return 1

    print(f"OK {len(files)} ADRs, numbered 0001-{len(files):04d}, each with one index row")
    return 0


if __name__ == "__main__":
    sys.exit(main())
