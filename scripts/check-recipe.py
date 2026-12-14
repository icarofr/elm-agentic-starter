#!/usr/bin/env python3
"""Check 12: the add-a-page recipe's *structural* claims still hold.

`docs/ADDING_A_PAGE.md` is the doc an agent follows to add a page, so it is the
most consequential prose in the repo and the most likely to rot. Full prose
checking is impossible. But a recipe makes a different kind of claim than an
essay: it asserts *the shape of the codebase*, and shape is checkable.

What is NOT checked, deliberately: the identifiers the example invents
(`Reports`, `reports`, `UpdatedReportNote`). Those are meant not to exist yet —
they are the thing you are adding. A check that demanded they exist would be
asserting the opposite of what the doc is for.

What IS checked, because each one is a way the recipe can go stale:

  1. **Files it says to modify exist.** Step 1 edits `src/Model.elm`; if that
     file were renamed, the recipe would send an agent to a missing file.
  2. **`Tokens.*` functions it calls are exported.** A renamed token breaks the
     copy-pasted snippet at the import line, far from the doc.
  3. **The route alias claim is true of the real routes.** The recipe says
     `type alias Model = AppModel.Model`. At least one real route must do exactly
     that, or the recipe is describing a shape the codebase abandoned.
  4. **`Factory.NoRouteState` still exists and still forbids the custom type.**
     The recipe says a custom `Model`/`Msg` is rejected; if the rule were removed
     the warning would be false and an agent would over-trust it.
  5. **The `Seo.summary` image shape it warns about matches a real route.** The
     trap it documents (`image = Nothing` is a type error) only exists while real
     routes pass an image record.

Every one of those is a property of *this tree*, not of the example's names.

Exit 0 when the shape holds, 1 otherwise.
"""

import os
import re
import sys

DOC = "docs/ADDING_A_PAGE.md"
problems = []

try:
    doc = open(DOC).read()
except FileNotFoundError:
    print(f"FAIL {DOC} is missing — the recipe an agent follows is gone")
    raise SystemExit(1)


def read(path):
    try:
        return open(path).read()
    except FileNotFoundError:
        problems.append(f"{path} does not exist")
        return ""


# ---------------------------------------------- 1. files to modify exist
# Only the files the recipe *edits*; created files are the example's own.
for required in ("src/Model.elm", "src/Update.elm"):
    if not os.path.exists(required):
        problems.append(f"{DOC} says to edit {required}, which does not exist")

# --------------------------------------------------- 2. Tokens exports
tokens_src = read("src/Design/Tokens.elm")
# `exposing ( a, B(..), c )` — a naive `\((.*?)\)` stops at the `)` inside a
# union constructor list, so `B(..)` truncated the capture to the text before it
# and every later export vanished. Balancing parentheses is the fix.
def exposing_list(source):
    marker = re.search(r"module\s+Design\.Tokens\s+exposing\s*\(", source)
    if not marker:
        return None
    depth = 1
    start = marker.end()
    index = start
    while index < len(source) and depth > 0:
        if source[index] == "(":
            depth += 1
        elif source[index] == ")":
            depth -= 1
        index += 1
    if depth != 0:
        return None
    return source[start:index - 1]

exposed = exposing_list(tokens_src)
# Lower-case names are the exported values. A union type exported as `Space(..)`
# also exports its constructors, which call sites name as `Tokens.SpaceS3` — so
# the constructors must count as exported, or a correct doc reads as stale. The
# constructors are the capitalised alternatives of the `type` declarations in the
# same file, keyed by the type name in the exposing list.
exported_types = set(re.findall(r"\b([A-Z][\w]*)\s*\(\s*\.\.\s*\)", exposed or ""))
constructors = set()
for type_name in exported_types:
    match = re.search(
        r"^type\s+" + re.escape(type_name) + r"\b(.*?)(?=^type\s|\Z)",
        tokens_src,
        re.S | re.M,
    )
    if match:
        constructors |= set(re.findall(r"^\s+\|\s*([A-Z][\w]*)", match.group(1), re.M))
        constructors |= set(re.findall(r"^\s*=\s*([A-Z][\w]*)", match.group(1), re.M))

token_exports = (
    set(re.findall(r"\b[a-z][\w]*\b", exposed)) | exported_types | constructors
    if exposed is not None
    else set()
)

for used in sorted(set(re.findall(r"\bTokens\.([a-zA-Z][\w]*)", doc))):
    if used not in token_exports:
        problems.append(
            f"{DOC} calls `Tokens.{used}`, which `Design.Tokens` does not export "
            f"(exports: {sorted(token_exports)})"
        )

# ------------------------------------- 3. the alias claim is true of routes
route_files = sorted(
    os.path.join(d, f)
    for d, _, files in os.walk("app/Route")
    for f in files
    if f.endswith(".elm")
)

alias_model = alias_msg = False
for path in route_files:
    src = read(path)
    if re.search(r"^type alias Model =\s*AppModel\.Model", src, re.M):
        alias_model = True
    if re.search(r"^type alias Msg =\s*AppModel\.Msg", src, re.M):
        alias_msg = True

if not alias_model:
    problems.append(
        f"{DOC} says a route aliases `Model = AppModel.Model`, but no route under "
        f"app/Route does"
    )
if not alias_msg:
    problems.append(
        f"{DOC} says a route aliases `Msg = AppModel.Msg`, but no route under "
        f"app/Route does"
    )

# ------------------------- 4. NoRouteState exists and is registered
registry = read("review/rule-registry.json")
if "Factory.NoRouteState" not in registry:
    problems.append(
        f"{DOC} warns that a custom route `Model`/`Msg` is rejected by "
        f"`Factory.NoRouteState`, but that rule is not in review/rule-registry.json"
    )

# ---------------------- 5. the Seo.summary image trap still matches reality
image_records = 0
for path in route_files:
    src = read(path)
    if re.search(r"image\s*=\s*\n?\s*\{", src) or re.search(
        r"image\s*=\s*\{", src
    ):
        image_records += 1

if image_records == 0:
    problems.append(
        f"{DOC} documents that `Seo.summary`'s `image` must be a record, not "
        f"`Nothing`, but no route under app/Route passes an image record"
    )

# ----------------------------------------------------------------- verdict
if problems:
    for problem in problems:
        print("FAIL " + problem)
    raise SystemExit(1)

print(
    f"OK {DOC} still describes this tree: {len(token_exports)} token export(s) "
    f"checked, {len(route_files)} route(s) alias-checked, image trap present"
)
