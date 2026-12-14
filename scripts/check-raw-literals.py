#!/usr/bin/env python3
"""Check 11c, second half: a `Tw.raw` string literal appears at most once.

Check 11c asks *where* the escape hatch is: `Tw.raw` may appear only inside the
sanctioned token module, at most a fixed number of times. That is a location
check, and a location check cannot see the other defect — the same literal
written twice inside the one module that is allowed to write it.

That is not hypothetical. In the project this check was ported from, an earlier
version exempted the token module on the reasoning that "the literal appearing
once there is the definition." The reasoning is only true for a literal that
appears *once* there: `font-[inherit]` appeared six times in that module,
`leading-[1.125rem]` three, and seven more literals twice. An exemption keyed on
the file rather than on the occurrence hid exactly the repetition the check
exists to find.

So the rule is per occurrence: every `Tw.raw` literal may be spelled **exactly
once**, anywhere in `src/` or `app/`, and that one spelling must be the body of a
named token. A second copy fails, in the token module or outside it.

This is a `Tw.raw`-only rule. A *named token* used five times is the intended
shape — that is what naming is for.

The two halves are complementary and neither subsumes the other: the location
check passes a token module that repeats `max-w-2xl` nine times; this one passes
a page that writes a single raw class inline.

Usage:
    python3 scripts/check-raw-literals.py

Exit codes: 0 every literal is spelled once, 1 otherwise.
"""

import os
import re
import sys

SCAN = ("src", "app")

#: `Tw.raw "…"`, allowing the string to sit on the following line. The literal
#: may contain escaped quotes and Tailwind's `[`/`(`.
RAW = re.compile(r'Tw\.raw\s+"((?:[^"\\]|\\.)*)"')

#: Elm block comments (`{- -}`, which nest) and line comments (`--`).
#:
#: Stripping is mandatory, not tidiness. Documenting the hatch means naming a
#: literal in prose — this module's own docs name `Tw.raw "max-w-shell"` — and the
#: first version of this check counted that mention as a second spelling. A check
#: whose subject includes its own explanation reports a failure that cannot be
#: fixed without deleting the explanation. `Design/Tokens.elm` carries an identical
#: note against the factory's location check, which hit the same trap.
BLOCK_COMMENT = re.compile(r"\{-.*?-\}", re.DOTALL)
LINE_COMMENT = re.compile(r"--[^\n]*")


def strip_comments(body: str) -> str:
    """Remove comments while preserving line count, so reported lines stay true."""
    body = BLOCK_COMMENT.sub(lambda m: "\n" * m.group(0).count("\n"), body)
    return LINE_COMMENT.sub("", body)


def elm_files():
    for root in SCAN:
        for directory, _dirs, names in os.walk(root):
            for name in names:
                if name.endswith(".elm"):
                    yield os.path.join(directory, name)


def main() -> int:
    #: `{literal: [(file, line)]}`, one entry per occurrence.
    seen: dict = {}
    for path in elm_files():
        try:
            with open(path, encoding="utf-8") as handle:
                body = strip_comments(handle.read())
        except (OSError, UnicodeDecodeError):
            continue
        for match in RAW.finditer(body):
            line = body.count("\n", 0, match.start()) + 1
            seen.setdefault(match.group(1), []).append((path, line))

    problems = []
    for literal, places in sorted(seen.items()):
        if len(places) > 1:
            where = ", ".join(f"{path}:{line}" for path, line in sorted(places))
            problems.append(
                f'Tw.raw "{literal}" is spelled {len(places)} times ({where}) '
                f"— name it once as a token and use the name"
            )

    if problems:
        print(
            f"FAIL {len(problems)} Tw.raw literal(s) repeat — repetition is a "
            f"token that was never named"
        )
        for problem in problems:
            print(f"     {problem}")
        return 1

    total = sum(len(places) for places in seen.values())
    print(f"OK {total} Tw.raw literal(s), each spelled once and named")
    return 0


if __name__ == "__main__":
    sys.exit(main())
