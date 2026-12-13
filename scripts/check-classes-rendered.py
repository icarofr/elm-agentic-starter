#!/usr/bin/env python3
"""Gate check 11b: every class the app renders has a rule in the shipped CSS.

**Why this is a parser and not a substring search.**

The first version of this check, written for a sibling repo, asked
`"'.' + class" not in css`. It passed a stylesheet that had deleted
`.border { ... }`, because `.border-t` and `.border-sand` were still present and
both contain the substring `.border`. A missing base rule shipped green.

That is the failure mode "verification by conformance" exists to avoid: the check
was written to agree with the CSS, not to test it. So this check does what a
browser does — it reads the *selector* of every rule, unescapes Tailwind's
escaping, and compares whole class tokens.

Two directions, both required:

1. **Rendered -> CSS.** Every class in the built HTML has a rule. This is the
   user-visible failure: an element styled in markup and not on screen.
2. **CSS -> rendered.** Every class in the built CSS is used somewhere. Not a
   correctness bug, but a bundle defect: it means Tailwind scanned a file it
   should not have, and the stylesheet is carrying dead weight.

Direction 1 is the gate. Direction 2 is a *budget with a named ceiling* rather
than a hard zero, because Tailwind legitimately emits a few structural rules
(`*, ::before` in preflight) with no class behind them; those are filtered by
construction below.

Usage: check-classes-rendered.py [--dist DIR]
"""

import glob
import html
import os
import re
import sys

# Tailwind's compiler escapes selector class names for special characters:
# `hover:bg-x` becomes `.hover\:bg-x`, `w-1/2` becomes `.w-1\/2`, `[a=b]` becomes
# `.\[a\=b\]`. A parser has to reverse that before comparing, or every variant
# class looks missing (which is how the first probe of this check produced a
# false "missing" on `hover:bg-accent-hover`).
UNESCAPE = re.compile(r"\\(.)")


def strip_comments(css: str) -> str:
    return re.sub(r"/\*.*?\*/", "", css, flags=re.DOTALL)


def selector_classes(selector: str) -> set:
    """Class tokens in one selector, unescaped.

    Walks the selector tracking whether we are inside a class token, so
    `.border:hover` yields `border` and not `border:hover` — the part after the
    colon is a pseudo-class on the element, not part of the class name.
    """
    found = set()
    buffer = []
    in_class = False
    # Escaped characters are literal parts of the name, so scan manually.
    i = 0
    while i < len(selector):
        char = selector[i]
        if char == "\\" and i + 1 < len(selector):
            if in_class:
                buffer.append(selector[i + 1])
            i += 2
            continue
        if char == "." and not in_class:
            in_class = True
            buffer = []
        elif in_class and (char.isalnum() or char in "-_"):
            buffer.append(char)
        else:
            if in_class and buffer:
                found.add("".join(buffer))
            in_class = False
            buffer = []
        i += 1
    if in_class and buffer:
        found.add("".join(buffer))
    return found


def css_classes(css: str) -> set:
    """Every class token that appears as a selector anywhere in the stylesheet.

    Takes the text immediately before each `{` (stopping at the previous brace,
    so a nested at-rule's inner selector is still seen), then splits it on the
    commas that separate a selector list.
    """
    css = strip_comments(css)
    found = set()
    for selector in re.findall(r"([^{}]+)\{", css):
        for one in selector.split(","):
            found |= selector_classes(one.strip())
    return found


def rendered_classes(dist: str) -> dict:
    """Class token -> first file it appeared in."""
    seen = {}
    for path in glob.glob(os.path.join(dist, "**", "*.html"), recursive=True):
        try:
            text = open(path, encoding="utf-8").read()
        except OSError:
            continue
        for match in re.finditer(r'class="([^"]*)"', text):
            # Attribute values are HTML-escaped; a class never contains `&`, so
            # unescape so a class with `[` or `>` survives.
            for name in html.unescape(match.group(1)).split():
                seen.setdefault(name, os.path.relpath(path, dist))
    return seen


def main() -> int:
    dist = "dist"
    if "--dist" in sys.argv:
        dist = sys.argv[sys.argv.index("--dist") + 1]

    sheets = glob.glob(os.path.join(dist, "assets", "*.css"))
    if len(sheets) != 1:
        print(f"FAIL expected exactly one built stylesheet, found {len(sheets)}")
        return 1

    css = open(sheets[0], encoding="utf-8").read()
    in_css = css_classes(css)
    rendered = rendered_classes(dist)

    if not rendered:
        print("FAIL no rendered HTML with a class attribute was found")
        return 1

    missing = sorted(c for c in rendered if c not in in_css)
    if missing:
        for name in missing:
            print(
                f"FAIL {rendered[name]} renders `{name}` but the stylesheet has no "
                f"`.{name}` rule"
            )
        return 1

    # Direction 2, as a ratio rather than a constant.
    #
    # Every class in the stylesheet traces to the safelist, and the safelist
    # traces to the Elm source. A class that appears in neither the built pages
    # nor a rendered state is still legitimate: `Account`'s signed-in row and the
    # `View order` link only render on states a static build never reaches, so
    # `flex-row`, `gap-3`, `items-center`, `text-accent`, and `underline` are all
    # real and all unrendered here.
    #
    # A fixed number would therefore be wrong in both directions: too tight as the
    # app grows, too loose to catch the bug it exists for. The bug — Tailwind
    # scanning the 14,700-line generated catalog — produces a *different order of
    # magnitude*: 1,842 surplus classes, 61× the rendered set. So the budget is a
    # ratio with generous headroom, and it names the measurement in its failure.
    allowed_ratio = 3.0
    surplus = sorted(in_css - set(rendered))
    ceiling = max(8, int(len(rendered) * allowed_ratio))
    if len(surplus) > ceiling:
        for name in surplus[:20]:
            print(f"FAIL stylesheet has `.{name}`, which no built page renders")
        print(
            f"FAIL {len(surplus)} unrendered classes exceed the budget of {ceiling} "
            f"({allowed_ratio:g}x the {len(rendered)} rendered) — Tailwind is "
            f"scanning beyond the safelist"
        )
        return 1

    print(
        f"OK {len(rendered)} rendered class(es), each with an exact rule; "
        f"{len(surplus)} safelisted-but-unrendered (budget {ceiling})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
