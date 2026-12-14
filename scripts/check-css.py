#!/usr/bin/env python3
"""Check 11: which stylesheets this repo may contain, and whether the one is real.

The thesis is that styling is named in Elm. `Factory.NoRawStyle` enforces the Elm
half, and it cannot see a `.css` file at all — so the filesystem half lives here.

**Why the question is not "is the count zero".** It used to be, when elm-css
could express `@font-face` in Elm. Tailwind v4 changes that: `@theme` registers a
design token with Tailwind's engine and `@font-face` has no utility form, so a
webfont policy with `size-adjust` and `ascent-override` *requires* a stylesheet.
The check therefore sharpens instead of loosening, to five questions:

  1. Is there exactly one hand-written stylesheet, and is it the named one?
  2. Does it declare `@import "tailwindcss"` — i.e. is it the Tailwind entry
     point, or a stylesheet that merely escaped the count?
  3. Does that import carry `source(none)`? Without it Tailwind scans the tree and
     compiles `.elm-tailwind/Tailwind.elm` — 14,700 lines of utility names — into
     the bundle. Measured here: 175 KB and 2,058 rules to style 30 classes. Check
     11d proves the *result*; this proves the *cause* is still absent, so a
     regression names the line to fix rather than only the size it produced.
  4. Does `index.js` import it? A file that exists and is never imported is the
     injected `<link>` failure with no `<link>` to catch.
  5. Is every other `.css` on disk either generated output declared in
     `review/rendered-types.json`, or absent?

Question 3 is the sharpening: without it the check is satisfiable by deleting the
stylesheet, and with only 1 and 2 it is satisfiable by keeping it and breaking it.

Usage:
    python3 scripts/check-css.py

Exit codes: 0 exactly one real entry point, 1 otherwise.
"""

import json
import os
import re
import sys

#: The one stylesheet this repo may author, relative to the repo root.
ALLOWED = {"app/style.css"}

#: The file that must import it into the client bundle.
ENTRY = "index.js"

#: The framework config that must not inject a `<link>`.
CONFIG = "elm-pages.config.mjs"

TAILWIND_IMPORT = re.compile(r"@import\s+[\x22\x27]tailwindcss[\x22\x27]")

#: The clause that stops Tailwind scanning the tree. Without it the Vite plugin
#: compiles every utility *name* in the generated catalog into a rule.
SOURCE_NONE = re.compile(r"@import\s+[\x22\x27]tailwindcss[\x22\x27]\s+source\(none\)")

CSS_IMPORT = re.compile(r"import\s+[\x22\x27]([^\x22\x27]+\.css)[\x22\x27]")
STYLESHEET_LINK = re.compile(r"rel=(?:\x22stylesheet\x22|\x27stylesheet\x27)")

SKIP_DIRS = {"node_modules", "elm-stuff", "dist", ".git", ".elm-pages", "gen", ".netlify"}

#: Generated directory names, wherever they appear. `generatedOutput` names them
#: relative to the repo root (`.elm-tailwind`), but `elm-tailwind-classes gen`
#: writes the same tree into `canary/.elm-tailwind/`, so a root-relative compare
#: alone treats the canary's copy as hand-written CSS. The name is the invariant;
#: the parent directory is not.
GENERATED_NAMES = {".elm-tailwind", "elm-stuff", ".elm-pages", "dist", "gen"}


def declared_generated():
    """Generated directories, from the same declaration check 5 reads.

    A second list of generated paths would drift from the first, and the two
    checks would disagree about what "generated" means — which is how a
    generated file becomes an unread one.
    """
    try:
        with open("review/rendered-types.json", encoding="utf-8") as handle:
            declaration = json.load(handle)
    except (OSError, ValueError) as exc:
        return None, "could not read review/rendered-types.json: %s" % exc
    return [d.strip("/") for d in declaration.get("generatedOutput", [])], None


def main():
    problems = []

    generated, error = declared_generated()
    if error:
        print("FAIL " + error)
        return 1

    def is_generated(relative):
        return any(
            entry in relative.split(os.sep)[:-1] for entry in GENERATED_NAMES
        ) or any(
            relative == entry or relative.startswith(entry + "/") for entry in generated
        )

    found = set()
    for dirpath, dirnames, filenames in os.walk("."):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for name in filenames:
            if not name.endswith(".css"):
                continue
            relative = os.path.join(dirpath, name)[2:]
            if is_generated(relative):
                continue
            if relative not in ALLOWED:
                problems.append(
                    "hand-written stylesheet "
                    + relative
                    + " — the only CSS this repo may contain is "
                    + ", ".join(sorted(ALLOWED))
                    + " (declared generated output excepted)"
                )
            found.add(relative)

    for relative in sorted(ALLOWED - found):
        problems.append(
            relative
            + " is the declared Tailwind entry point but does not exist — "
            "the stylesheet the client bundle imports is missing"
        )

    for relative in sorted(ALLOWED & found):
        try:
            with open(relative, encoding="utf-8") as handle:
                body = handle.read()
        except OSError:  # noqa: BLE001 - the message is the verdict
            problems.append(relative + " could not be read")
            continue
        if not TAILWIND_IMPORT.search(body):
            problems.append(
                relative
                + " is the declared Tailwind entry but contains no "
                '@import "tailwindcss" — it is a stylesheet, not the entry point'
            )
        elif not SOURCE_NONE.search(body):
            problems.append(
                relative
                + ' imports "tailwindcss" without source(none) — Tailwind then '
                "scans the tree, and .elm-tailwind/Tailwind.elm is 14,700 lines of "
                "utility names, so the stylesheet ships rules no page can use "
                "(175 KB to serve 8 KB; check 11d measures the result)"
            )

    entry_imports = []
    if os.path.exists(ENTRY):
        with open(ENTRY, encoding="utf-8") as handle:
            entry_imports = CSS_IMPORT.findall(handle.read())
    for relative in sorted(ALLOWED & found):
        base = os.path.basename(relative)
        imported = any(
            candidate.lstrip("./") == relative or candidate.lstrip("./").endswith(base)
            for candidate in entry_imports
        )
        if not imported:
            problems.append(
                ENTRY
                + " does not import "
                + relative
                + " — Tailwind's CSS never reaches the bundle, so HMR and the "
                "production stylesheet both stop working"
            )

    if os.path.exists(CONFIG):
        with open(CONFIG, encoding="utf-8") as handle:
            for number, line in enumerate(handle, 1):
                if STYLESHEET_LINK.search(line) and not line.strip().startswith("//"):
                    problems.append(
                        CONFIG + ":" + str(number) + " injects a stylesheet <link>"
                    )

    if problems:
        for problem in problems:
            print("FAIL " + problem)
        return 1

    print(
        "OK exactly one hand-written stylesheet ("
        + ", ".join(sorted(ALLOWED))
        + ') declares @import "tailwindcss" source(none), is imported by '
        + ENTRY
        + ", and no stylesheet is injected"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
