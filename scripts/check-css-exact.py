#!/usr/bin/env python3
"""Check 11d: the stylesheet is exactly the safelist, and stays small.

**The hole 11b cannot see.** Check 11b proves `rendered ⊆ stylesheet`: every
class the built HTML carries has a rule. It says nothing about the other
direction, and the other direction is where the over-ship lived. A stylesheet
that defines every rendered class *and* 2,000 classes nothing can name passes it
immediately — which is exactly what a bare `@import "tailwindcss"` produces, by
compiling `.elm-tailwind/Tailwind.elm`'s 14,700 generated lines into rules.
Measured on the sibling project this check came from: 185,829 bytes and 2,286
rules to style 229 rendered classes, with 11b green the whole time.

The invariant is **set equality**, not a size heuristic, because equality fails in
both directions and names which one broke:

  * **over-ship** — a rule whose class the safelist lacks is a rule no Elm code
    can name. Under `source(none)` this is empty by construction; if it is not,
    the source list widened again (a bare import, a stray `@source`, a plugin
    that re-enables scanning).
  * **under-ship** — a safelist class with no rule is a class the app names and
    Tailwind refused. Check 11b only knows classes that reached *this* build's
    HTML; a token used on one route, behind a `case`, or in a component the build
    never renders is invisible to it and visible here.

The byte ceilings are the blunt guard, kept because they are the only one that
still works if the safelist itself grows. They are a *cliff far above today's
value*, not a target: a budget that must be hit is a budget met by emitting less.

Usage:
    python3 scripts/check-css-exact.py [--dist DIR]

Exit codes: 0 exact and within budget, 1 otherwise.
"""

import argparse
import glob
import gzip
import importlib.util
import os
import sys

#: Uncompressed ceiling. Today: 8,161 bytes for 35 classes (≈233 B/class). The
#: over-ship this check exists to catch measured 175,000 bytes in this repo, so a
#: return of it cannot pass while ordinary token growth can.
MAX_BYTES = 24 * 1024

#: Compressed ceiling, because that is what a visitor downloads. Today ≈2.4 KB.
MAX_GZIP_BYTES = 8 * 1024

#: The extractor's output, written by `elm-tailwind-classes` on every build.
SAFELIST = os.path.join(".elm-tailwind", "safelist.txt")


def load_render_check():
    """`check-classes-rendered.py`'s parser, not a second copy of it.

    Two parsers would drift, and the parity between 11b and 11d is the whole
    point: 11b proves rendered ⊆ stylesheet, 11d proves safelist == stylesheet,
    so together rendered ⊆ safelist. That chain is only sound if both checks
    agree on what "defines a class" means.
    """
    here = os.path.dirname(os.path.abspath(__file__))
    spec = importlib.util.spec_from_file_location(
        "check_classes_rendered", os.path.join(here, "check-classes-rendered.py")
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dist", default="dist")
    args = parser.parse_args()

    if not os.path.isfile(SAFELIST):
        # Fail-closed. An absent safelist means the extractor did not run, and a
        # comparison against an empty set would "pass" by proving nothing.
        print(f"FAIL no {SAFELIST} — run `npm run build` first (the check proved nothing)")
        return 1

    safelist = set(open(SAFELIST, encoding="utf-8").read().split())
    if not safelist:
        print(f"FAIL {SAFELIST} is empty — the extractor emitted nothing")
        return 1

    paths = sorted(
        glob.glob(os.path.join(args.dist, "assets", "*.css")),
        key=os.path.getsize,
        reverse=True,
    )
    if not paths:
        print(f"FAIL no stylesheet under {args.dist}/assets/ — the build emitted none")
        return 1

    render = load_render_check()
    defined: set = set()
    for path in paths:
        with open(path, encoding="utf-8") as handle:
            defined |= render.css_classes(handle.read())

    if not defined:
        print(
            f"FAIL no class selectors parsed from {len(paths)} stylesheet(s) — "
            "the check proved nothing"
        )
        return 1

    raw = sum(os.path.getsize(path) for path in paths)
    compressed = 0
    for path in paths:
        with open(path, "rb") as handle:
            compressed += len(gzip.compress(handle.read(), 9))

    problems = []

    over = sorted(defined - safelist)
    if over:
        problems.append(
            f"{len(over)} rule(s) are emitted for classes the safelist does not "
            "contain — the stylesheet is scanning a source it should not"
        )
        for cls in over[:15]:
            problems.append(f"     over-shipped: {cls}")
        if len(over) > 15:
            problems.append(f"     … and {len(over) - 15} more")

    under = sorted(safelist - defined)
    if under:
        problems.append(
            f"{len(under)} safelist class(es) produced no rule — the app names them "
            "and Tailwind refused them, so they style nothing"
        )
        for cls in under[:15]:
            problems.append(f"     under-shipped: {cls}")
        if len(under) > 15:
            problems.append(f"     … and {len(under) - 15} more")

    if raw > MAX_BYTES:
        problems.append(
            f"the stylesheet is {raw:,} bytes, over the {MAX_BYTES:,} ceiling "
            f"({raw / MAX_BYTES:.2f}×) — this is the size of the over-ship bug"
        )
    if compressed > MAX_GZIP_BYTES:
        problems.append(
            f"the gzipped stylesheet is {compressed:,} bytes, over the "
            f"{MAX_GZIP_BYTES:,} ceiling ({compressed / MAX_GZIP_BYTES:.2f}×)"
        )

    if problems:
        for problem in problems:
            # Indented entries are examples under a headline; they carry the count
            # that matters above them and would only add noise to a verdict.
            print(problem if problem.startswith("     ") else "FAIL " + problem)
        return 1

    print(
        f"OK the stylesheet is exactly the safelist ({len(defined)} classes, "
        f"{raw:,} bytes, {compressed:,} gzipped of {MAX_BYTES:,}/{MAX_GZIP_BYTES:,})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
