"""Doc integrity: the three checks that keep the docs from lying.

Checks 13, 14 and 15 of the gate, extracted so the whole-tree gate and the
change-scoped check run the same code (ADR 0016: a check that exists in only one
of the two is a drift bug).

  13. The comment allowlist matches reality, in both directions.
  14. Every markdown link and backticked repo path resolves on disk.
  15. Every domain type is named in GLOSSARY.md, and every glossary `type` row
      names a type that exists.

Prints one `OK <summary>` or `FAIL <reason>` per check, then a combined verdict.
Exits 1 if any failed.

Usage: python3 scripts/doc-integrity.py [--only=13,14,15]
"""

import os
import re
import sys
from pathlib import Path


DOCS = [
    "AGENTS.md",
    "README.md",
    "CONVENTIONS.md",
    "GLOSSARY.md",
    "docs/GATE.md",
    "docs/GUARANTEES.md",
    "docs/ADDING_A_PAGE.md",
    "docs/AGENT-STACKS.md",
    "docs/adr/README.md",
    "docs/lint-opt-outs.md",
    "docs/coding-standards.md",
    "docs/COMPARISON.md",
    "docs/RETRO.md",
    ".claude/skills/delete-comment/SKILL.md",
]

# A doc added to `docs/` and forgotten here is checked by nothing, which is the
# same "derived vs trusted" mistake as a hand-written count. ADRs are excluded
# from link checking on purpose: they are append-only records, and a link that
# pointed at a file renamed ten commits later is a true record of that moment,
# not a stale pointer to fix.
DOCS_DIR = Path(__file__).resolve().parent.parent / "docs"

EXTERNAL = ("http://", "https://", "mailto:")


def slug(heading):
    """GitHub's heading anchor: lowercase, drop punctuation, spaces to hyphens."""
    text = heading.strip().lower()
    text = re.sub(r"[^\w\s-]", "", text)
    return text.strip().replace(" ", "-")


def anchors(doc):
    """Every heading anchor a page defines."""
    body = open(doc).read()
    return {slug(h) for h in re.findall(r"^#{1,6}\s+(.+)$", body, re.M)}


def has_non_docs_comment(body):
    """True when the module has a comment that is not a `@docs` block.

    ADR 0014 permits the `@docs` line because Elm requires it to expose a
    module's values; everything else needs an allowlist entry.
    """
    for line in body.split("\n"):
        if line.strip().startswith("--"):
            return True
    for match in re.finditer(r"\{-\|(.*?)-\}", body, re.S):
        if "@docs" not in match.group(1):
            return True
    for _ in re.finditer(r"\{-(?!\|)(.*?)-\}", body, re.S):
        return True
    return False


def comment_allowlist():
    """Check 13: the allowlist in Factory.NoComment describes reality.

    The rule enforces one direction (a comment in an unlisted file fails). This is
    the other direction, and it is the one that rots: a file whose comments were
    deleted but which stays listed looks handled and is not.

    A failed parse must never read as a pass. An earlier version of this check
    used a regex that matched neither block, produced two empty lists, and
    printed "allowlist matches reality: 0 app files" while the gate went green.
    """
    problems = []

    doc = "docs/adr/0014-comments-are-adrs.md"
    if not os.path.exists(doc):
        problems.append(f"{doc} is missing")
    elif "allowlist" not in open(doc).read():
        problems.append("ADR 0014 does not describe the comment allowlist")

    rule = "review/src/Factory/NoComment.elm"
    if not os.path.exists(rule):
        problems.append("Factory.NoComment.elm is missing")
        return problems, ""

    source = open(rule).read()
    list_block = re.search(r"allowlist\s*=\s*\[(.*?)\]", source, re.S)
    if not list_block:
        problems.append("could not parse the allowlist from Factory.NoComment")
        return problems, ""

    listed = re.findall(r'"([^"]+\.elm)"', list_block.group(1))

    # Every listed file must exist and must still have a comment.
    for path in listed:
        if not os.path.exists(path):
            problems.append(f"allowlist names {path}, which does not exist")
            continue
        if not has_non_docs_comment(open(path).read()):
            problems.append(
                f"allowlist names {path}, but it has no comments left — delete the entry"
            )

    # Every source file with a non-docs comment must be listed, or the rule is
    # not the thing enforcing the ban.
    for root in ("src", "app", "tests", "review/src"):
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if d != "elm-stuff"]
            for name in filenames:
                if not name.endswith(".elm"):
                    continue
                path = os.path.join(dirpath, name)
                if has_non_docs_comment(open(path).read()) and path not in listed:
                    problems.append(
                        f"{path} has a non-docs comment but is not on the allowlist "
                        f"— the rule would reject it"
                    )

    return problems, f"allowlist matches reality: {len(listed)} app files"


def _adr_names():
    """Every ADR file name, computed once per process."""
    global _ADR_NAMES
    if _ADR_NAMES is None:
        _ADR_NAMES = (
            sorted(os.listdir("docs/adr")) if os.path.isdir("docs/adr") else []
        )
    return _ADR_NAMES


_ADR_NAMES = None


def doc_pointers():
    """Check 14: every pointer in the docs resolves.

    Navigation is the expensive part of an agent session: 83% of the shell
    commands across ten sessions were reading, listing or searching. A pointer to
    a renamed file costs a full exploration loop, and the agent concludes the doc
    is wrong about everything, not just that path.
    """
    docs = list(DOCS) + sorted(
        str(path.relative_to(Path(__file__).resolve().parent.parent))
        for path in DOCS_DIR.glob("*.md")
        if str(path.relative_to(Path(__file__).resolve().parent.parent)) not in DOCS
    )
    if os.path.isdir("docs/adr"):
        for name in sorted(os.listdir("docs/adr")):
            if name.endswith(".md") and name != "README.md":
                docs.append("docs/adr/" + name)

    problems = []
    for doc in docs:
        if not os.path.exists(doc):
            problems.append(f"{doc} is missing")
            continue
        base = os.path.dirname(doc)
        body = open(doc).read()

        for match in re.finditer(r"\[[^\]]+\]\(([^)]+)\)", body):
            target = match.group(1)
            if target.startswith(EXTERNAL):
                continue
            # An intra-page anchor is a pointer too, and one no other check looks
            # at. `#` used to be in EXTERNAL, which meant every `#heading` link
            # resolved by default; a renamed heading then left a dead link that
            # nothing reported. Cookout checks its anchors (docs-anchors.ts) for
            # the same reason.
            if target.startswith("#"):
                if target[1:] and target[1:] not in anchors(doc):
                    problems.append(
                        f"{doc} links to {target}, which is not a heading in that page"
                    )
                continue
            if not os.path.exists(os.path.normpath(os.path.join(base, target))):
                problems.append(f"{doc} links to {target}, which does not exist")

        # A backticked repo path is a pointer too. Only names with an extension,
        # so prose like `src/` is not guessed at.
        for match in re.finditer(
            r"`((?:docs|skills|review|scripts|src|app|canary)/[A-Za-z0-9_./-]+"
            r"\.(?:md|json|elm|sh|py|js))`",
            body,
        ):
            target = match.group(1)
            if not os.path.exists(target):
                problems.append(f"{doc} names {target}, which does not exist")

        # **"See ADR NNNN" is a pointer, and it was unchecked.** A citation is how
        # a doc hands off its reasoning: the reader is told the decision is
        # recorded, follows the number, and finds nothing — or, worse, finds an
        # unrelated decision under that number. Two existed in this tree when this
        # check was added: `app/style.css` cited an ADR 0027 that was never
        # written, and a new ADR cited 0036 as though it were already numbered.
        # Both were written by an agent, which is the case the check is for: a
        # number is easy to invent and invisible to every other check.
        # `Cookout's ADR 0170` is somebody else's numbering, and checking it
        # against this repo's files would be a false positive. A citation with a
        # possessive in front names another project's record.
        for match in re.finditer(r"(?<!'s )\bADR\s+(\d{4})\b", body):
            number = match.group(1)
            if number == "0000":
                continue
            if not os.path.exists(f"docs/adr/{number}-"):
                # The file name carries a slug, so glob the prefix.
                exists = any(
                    name.startswith(number + "-") for name in _adr_names()
                )
                if not exists:
                    problems.append(
                        f"{doc} cites ADR {number}, which does not exist"
                    )

    return problems, f"every doc pointer and ADR citation resolves ({len(docs)} docs)"


def glossary():
    """Check 15: the glossary names the real things, both directions.

    The glossary is the naming authority. That discipline is only real if
    something fails when it is skipped. Without this, renaming `RemoteData` to
    `Remote` leaves an authority that says the wrong word, and an authority that
    is wrong once is ignored thereafter.
    """
    if not os.path.exists("GLOSSARY.md"):
        return ["GLOSSARY.md is missing"], ""

    body = open("GLOSSARY.md").read()
    problems = []

    declared = []
    for dirpath, _dirnames, filenames in os.walk("src/Domain"):
        for name in filenames:
            if not name.endswith(".elm"):
                continue
            source = open(os.path.join(dirpath, name)).read()
            for match in re.finditer(
                r"^(?:type(?: alias)?)\s+([A-Z][A-Za-z0-9_]*)", source, re.M
            ):
                declared.append(match.group(1))

    for name in sorted(set(declared)):
        if f"**{name}**" not in body:
            problems.append(f"src/Domain declares {name}, which GLOSSARY.md does not name")

    # Every row the glossary marks as a `type` must be a real declaration.
    sources = []
    for dirpath, _dirnames, filenames in os.walk("src"):
        for name in filenames:
            if name.endswith(".elm"):
                sources.append(open(os.path.join(dirpath, name)).read())

    for row in body.split("\n"):
        if not row.startswith("|"):
            continue
        cells = [cell.strip() for cell in row.strip("|").split("|")]
        if len(cells) < 2 or cells[1] != "type":
            continue
        term = cells[0].strip("* ")
        if not any(
            re.search(rf"^type(?: alias)?\s+{re.escape(term)}\b", source, re.M)
            for source in sources
        ):
            problems.append(f"GLOSSARY.md calls {term} a type, but src declares no such type")

    # 3. A type row is approved only with a dated citation. A type is the point at
    #    which a word stops being prose and becomes the code's vocabulary, so an
    #    uncited one is a word nobody decided on (GLOSSARY.md, "Approval").
    for row in body.split("\n"):
        if not row.startswith("|"):
            continue
        cells = [cell.strip() for cell in row.strip("|").split("|")]
        if len(cells) < 2 or cells[1] != "type":
            continue
        term = cells[0].strip("* ")
        if "Approved:" not in row:
            problems.append(
                f"GLOSSARY.md calls {term} a type without an Approved: citation "
                f"— a type is the code's vocabulary, so it needs a dated decision"
            )

    return problems, f"glossary names {len(set(declared))} domain type(s)"


def harness_rows():
    """
    GUARANTEES.md states how many rows `scripts/self-test.sh` contains, and that
    number is the file's central promise: the count is the reader's only cue for
    how much of the gate has been adversarially tested. It said "29 rows" while
    the script had 34, because adding a row is a local edit and updating a
    sentence in another file is not.

    A number that describes a file can be derived from that file, so it is. The
    parse is deliberately loose — the row helpers and their counts — because the
    claim being checked is the total, not the wording around it.
    """
    root = Path(__file__).resolve().parent.parent
    script = root / "scripts/self-test.sh"
    doc = root / "docs/GUARANTEES.md"

    # `run_green` is a fifth verdict: the tree is *correct* and the gate must stay
    # green. `run_one` cannot express that, because a green gate satisfies "the
    # expected string is absent" trivially — a rule that fires on working code
    # would pass every rejection row about the code it is supposed to reject.
    helpers = ("run_one", "run_holds", "run_shows", "run_user_break", "run_green")
    counts = {helper: 0 for helper in helpers}
    for line in script.read_text().splitlines():
        for helper in helpers:
            if line.startswith(helper + " "):
                counts[helper] += 1
    actual = sum(counts.values())

    # **Each count is a labelled claim, and each document states the same ones.**
    # Matching a whole sentence with one regex drifted twice while this file was
    # being written: inserting a `run_green` clause into the middle of the prose
    # broke the pattern and the check reported "no row count stated" — true of
    # the regex and false of the page. Each pattern below captures the number
    # that precedes its own phrase, so a document can be re-wrapped, re-ordered
    # or extended and still be read. What it cannot do is change a number.
    #
    # GATE.md was checked for *existence* only, so its table count drifted to 47
    # while the script had 48: the same defect GUARANTEES.md had, in the file that
    # tells a reader what the numbers mean. Both are derived now, from one table
    # of claims, so they cannot disagree with each other or with the script.
    CLAIMS = (
        ("rows", r"(\d+) rows"),
        ("run_one", r"(\d+) asserted to (?:be caught|fail)"),
        ("run_holds", r"(\d+) asserted to \*?hold\*?"),
        ("run_shows", r"(\d+) asserted to print an invariant"),
        ("run_user_break", r"(\d+) asserted to turn the gate red"),
        ("run_green", r"(\d+) asserted to leave a correct tree green"),
    )

    def flattened(text: str) -> str:
        """Collapse whitespace and markdown emphasis.

        The claim is a number, not a line break or a font. GATE.md writes
        `*hold*` and re-wraps its paragraph; neither may make a stated count
        invisible to this check.
        """
        bare = re.sub(r"\*([^*]+)\*", r"\1", text)
        return re.sub(r"\s+", " ", bare)

    counts["rows"] = actual
    problems = []
    checked = []
    for name, path in (
        ("GUARANTEES.md", "docs/GUARANTEES.md"),
        ("GATE.md", "docs/GATE.md"),
    ):
        body = flattened((root / path).read_text())
        for key, pattern in CLAIMS:
            found = re.search(pattern, body)
            if not found:
                problems.append(f"{name} no longer states the {key} count")
                continue
            stated = int(found.group(1))
            if stated != counts[key]:
                problems.append(
                    f"{name} claims {stated} for {key}, but the harness has "
                    f"{counts[key]}"
                )
        checked.append(name)

    if problems:
        return problems, ""

    breakdown = ", ".join(f"{counts[h]} {h}" for h in helpers)
    return [], f"{actual} self-test rows ({breakdown}) match GUARANTEES.md and GATE.md"


def control_labels():
    """
    ADR 0020 says a control's label is a claim the suite must hold. That rule was
    applied to the controls that revealed it and not to the surface it describes:
    relabelling the Save button "Delete account" left 46 tests passing and the
    gate green, because no test named the rendered text.

    The substitute for a rule that cannot see meaning is a check that the text is
    *asserted somewhere*. This one derives every literal label a control renders
    and requires it in a `Selector.text` assertion in `tests/ViewTest.elm`.

    Counting a bare substring would be blind in exactly the way that matters:
    "Save" appears five times in `UpdateTest.elm` already, as part of
    `ClickedSaveAccount`. The label was still unasserted. So the test must be a
    rendered-text assertion, not a mention.
    """
    root = Path(__file__).resolve().parent.parent
    pages = sorted((root / "src/Page").glob("*.elm"))
    view_tests = (root / "tests/ViewTest.elm").read_text()
    asserted = set(re.findall(r'Selector\.text\s+"([^"]+)"', view_tests))

    labels = []
    for page in pages:
        source = page.read_text()
        for match in re.finditer(r'Tokens\.button\s+\w+\s+"([^"]+)"', source):
            labels.append((page.name, match.group(1)))
        for match in re.finditer(
            r'Tokens\.link\s*\{[^}]*label\s*=\s*"([^"]+)"', source, re.S
        ):
            labels.append((page.name, match.group(1)))

    missing = [f"{page}: {label!r}" for page, label in labels if label not in asserted]
    if missing:
        return (
            [
                f"a control's label is not asserted by any view test: {item}"
                for item in missing
            ],
            "",
        )

    return [], f"{len(labels)} control labels each named by a view test"


def portable_mutations():
    """
    Check 23: `scripts/self-test.sh` never calls `sed -i`.

    The harness documents the rule in a fourteen-line comment — BSD and GNU
    disagree on `sed -i`, so a row written on a Mac no-ops on Linux — and then a
    row broke it anyway. Measured on CI: "silencing an application directory" was
    the only failure in 52 rows, and it failed as `DEAD ROW: the mutation changed
    no file`, which is the harness correctly refusing to award a green to a test
    that ran nothing. Locally the same row passed, because the mutation happened.

    A documented hazard with no check is a hazard waiting for the next edit. This
    derives the claim: the only sanctioned way to edit a copy is `mutate`, which
    writes through a temp file on both platforms.
    """
    root = Path(__file__).resolve().parent.parent
    script = (root / "scripts/self-test.sh").read_text()

    problems = []
    for number, line in enumerate(script.splitlines(), 1):
        # The row that proves this check works writes the forbidden spelling on
        # purpose, inside a quoted mutation, so the string appears in this file.
        # Exempt only that construction: a line whose `sed -i` sits inside a
        # `printf` payload being appended to a *copy*, never executed here.
        if "printf" in line and "sed -i" in line:
            continue
        if line.lstrip().startswith("#"):
            continue
        # The third argument of a row is the message the gate must print, in
        # double quotes; the mutation itself is the second, in single quotes. So
        # a `sed -i` in a double-quoted argument is prose about the check, not a
        # call to sed. This is a claim about the harness's shape, and the shape is
        # enforced by `run_one` taking exactly three positional arguments.
        if re.match(r'\s+"', line):
            continue
        if "sed -i" in line:
            problems.append(
                f"self-test.sh:{number} calls `sed -i`, which no-ops on Linux; "
                f"use `mutate` instead"
            )

    return problems, "every harness mutation is portable"


def main(argv):
    only = None
    for arg in argv:
        if arg.startswith("--only="):
            only = {int(part) for part in arg.split("=", 1)[1].split(",") if part}

    checks = [
        ("13", comment_allowlist),
        ("14", doc_pointers),
        ("15", glossary),
        ("21", harness_rows),
        ("22", control_labels),
        ("23", portable_mutations),
    ]
    failed = 0

    for number, check in checks:
        if only is not None and int(number) not in only:
            continue
        problems, summary = check()
        if problems:
            for problem in problems:
                print(f"FAIL {number}: {problem}")
            failed += 1
        else:
            print(f"OK {number}: {summary}")

    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
