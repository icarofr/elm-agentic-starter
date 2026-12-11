"""Strip comments from Elm modules, preserving module documentation's @docs.

Deletion is the whole point of ADR 0014, so this is intentionally blunt: a
`{-| ... -}` block keeps only its `@docs` line (Elm requires it to expose a
module's values), and every other comment goes.

Usage:  python3 scripts/strip-comments.py FILE.elm [FILE.elm ...]
        python3 scripts/strip-comments.py --check FILE.elm   # report only
"""

import sys


def strip(lines):
    out = []
    i = 0
    while i < len(lines):
        stripped = lines[i].lstrip()
        indent = lines[i][: len(lines[i]) - len(stripped)]

        if stripped.startswith("{-|"):
            # Module or declaration documentation. Collect the block.
            block = [lines[i]]
            while "-}" not in block[-1] and i + 1 < len(lines):
                i += 1
                block.append(lines[i])
            docs = [ln for ln in block if ln.strip().startswith("@docs")]
            if docs:
                body = " ".join(ln.strip() for ln in docs)
                out.append(f"{indent}{{-| {body} -}}\n")
            i += 1
            continue

        if stripped.startswith("{-"):
            while "-}" not in lines[i] and i + 1 < len(lines):
                i += 1
            i += 1
            continue

        if stripped.startswith("--"):
            i += 1
            continue

        # Trailing comment on a code line is left alone: it is rare here, and
        # removing it risks mangling a string literal containing "--".
        out.append(lines[i])
        i += 1
    return out


def collapse_blank_runs(lines):
    out = []
    for ln in lines:
        if ln.strip() == "" and out and out[-1].strip() == "":
            continue
        out.append(ln)
    return out


def main(argv):
    check_only = "--check" in argv
    paths = [a for a in argv if not a.startswith("--")]
    for path in paths:
        original = open(path).read()
        had = sum(1 for ln in original.split("\n")
                  if ln.strip().startswith(("{-", "--")))
        new = "\n".join(collapse_blank_runs(strip(original.split("\n"))))
        after = sum(1 for ln in new.split("\n")
                    if ln.strip().startswith(("{-", "--")))
        if check_only:
            print(f"{path}: {had} -> {after} comment lines")
            continue
        open(path, "w").write(new)
        print(f"{path}: removed {had - after} (left {after})")


if __name__ == "__main__":
    main(sys.argv[1:])
