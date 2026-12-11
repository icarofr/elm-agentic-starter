"""The lint opt-outs guard.

`docs/lint-opt-outs.md` is the record of every rule this repo silences. This
script is what makes that record true: it reads `ReviewConfig.ignoredDirectories`
and fails in BOTH directions.

  - a directory the config ignores, with no row in the doc: a silent exemption
  - a row in the doc naming a directory the config does not ignore: a stale
    reason, which is worse than none because it looks considered

Same two-direction discipline as the comment allowlist (check 13). One direction
rots silently; both directions do not.

Usage: python3 scripts/lint-opt-outs.py
"""

import os
import re
import sys


CONFIG = "review/src/ReviewConfig.elm"
DOC = "docs/lint-opt-outs.md"


def ignored_directories():
    source = open(CONFIG).read()
    block = re.search(
        r"ignoredDirectories\s*:\s*List String\s*ignoredDirectories\s*=\s*\[(.*?)\]",
        source,
        re.S,
    )
    if block is None:
        return None
    return re.findall(r'"([^"]+)"', block.group(1))


def documented():
    """The directories the `## Ignored directories` table explains.

    Scoped to that section on purpose: the "considered and rejected" table also
    has backticked rows, but those are rule names, not paths, and conflating the
    two makes the guard report a stale path for a rejected rule.
    """
    body = open(DOC).read()
    section = re.search(
        r"^## Ignored directories$(.*?)(?=^## |\Z)", body, re.S | re.M
    )
    if section is None:
        return None

    rows = set()
    for row in section.group(1).split("\n"):
        if not row.startswith("|"):
            continue
        first = row.strip("|").split("|")[0].strip()
        match = re.fullmatch(r"`([^`]+)`", first)
        if match is not None:
            rows.add(match.group(1))
    return rows


def main():
    for path in (CONFIG, DOC):
        if not os.path.exists(path):
            print(f"FAIL {path} is missing", file=sys.stderr)
            return 1

    ignored = ignored_directories()
    if ignored is None:
        print(
            f"FAIL could not parse ignoredDirectories from {CONFIG}",
            file=sys.stderr,
        )
        return 1

    rows = documented()
    problems = []

    for directory in ignored:
        if directory not in rows:
            problems.append(
                f"{CONFIG} ignores {directory}, but {DOC} has no row explaining why"
            )

    for directory in sorted(rows):
        if directory not in ignored:
            problems.append(
                f"{DOC} explains {directory}, but {CONFIG} does not ignore it "
                f"— the reason is stale"
            )

    if problems:
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        return 1

    print(f"OK {len(ignored)} ignored director{'y' if len(ignored) == 1 else 'ies'}, each with a reason")
    return 0


if __name__ == "__main__":
    sys.exit(main())
