#!/usr/bin/env bash
# The diff-based config guard: loosening is a reviewed act, not a quiet edit.
#
# WHY THIS EXISTS, NEXT TO THE STATE-BASED GUARD
#
# `scripts/verify.sh` check 5 already refuses the *spellings* of silencing it
# knows: an `ignoredDirectories` entry inside a source directory, an
# `ignoreErrorsForFiles` call, a second `ignoreErrorsForDirectories`. That is a
# state check — it asks "is the config in an acceptable shape now?"
#
# A state check cannot see a loosening it was not written for. The rule set is
# data (`rule-registry.json`, `rendered-types.json`, `ReviewConfig.elm`,
# `elm.json`), and *any* edit that shrinks it is the thing to catch: deleting a
# canary, removing a rule from `config`, re-triaging a renderer as
# `nonRendering`, dropping a dependency so its renderer declaration becomes
# vacuous. Each of those passes every state check, because the result is
# internally consistent.
#
# So this guard asks a different question: **compared to the merge base, did the
# guard surface get weaker?** If so, the commit must say who approved it.
#
# WHAT COUNTS AS LOOSENING
#
#   rule-registry.json      fewer rules, fewer canaries, fewer falsePositive or
#                           knownLimit entries for any rule
#   ReviewConfig.elm        fewer entries in `config`, fewer ids in
#                           `requiredRuleIds`, more ignored directories
#   rendered-types.json     a package moved out of a declared renderer list, or
#                           added to `nonRendering`
#   elm.json                a direct dependency removed (its triage entry would
#                           then be a phantom, and the check that would notice is
#                           the one being edited)
#
# The comparison is **count-based per file**, not line-based, because a reorder
# is not a loosening and a line diff cannot tell the difference. It is
# deliberately coarse: it is a tripwire, not a proof.
#
# APPROVAL
#
# A commit that loosens must carry a trailer:
#
#     Lint-approved-by: <github handle or full name>
#
# The trailer is read from the commit messages in the range, not from a file, so
# the approval lives with the change in history and cannot be silently dropped.
# There is deliberately no `--force` flag and no environment-variable escape: a
# local override would be the first thing an agent reaches for, and the whole
# point is that a human has to be in the loop.
#
# CI-ONLY, BY DESIGN
#
# This needs git history and a merge base. Locally that is awkward (rebases,
# shallow clones, work-in-progress commits), and a guard that fires on a human's
# scratch branch teaches people to bypass it. CI has the merge base for every PR
# and a clean history for every push, so this runs there and only there.
#
# Exit codes: 0 pass, 1 loosening without approval, 2 cannot evaluate.

set -uo pipefail

cd "$(dirname "$0")/.."

base="${1:-}"
if [ -z "$base" ]; then
  if [ -n "${LINT_GUARD_BASE:-}" ]; then
    base="$LINT_GUARD_BASE"
  elif [ -n "${GITHUB_BASE_REF:-}" ]; then
    base="origin/${GITHUB_BASE_REF}"
  else
    # Local and unknown-remote fallbacks, in order. A default of `origin/main`
    # alone silently skips on every repo whose branch is `master`, which is a
    # guard that reports SKIP and looks healthy — the failure this repo is built
    # to avoid.
    for candidate in origin/main origin/master main master HEAD~1; do
      if git rev-parse --verify --quiet "$candidate" >/dev/null; then
        base="$candidate"
        break
      fi
    done
  fi
fi

if ! git rev-parse --git-dir >/dev/null 2>&1; then
  echo "SKIP not a git checkout"
  exit 0
fi

if ! merge_base="$(git merge-base "$base" HEAD 2>/dev/null)"; then
  echo "SKIP cannot compute a merge base against '$base' — nothing to compare"
  exit 0
fi

if [ "$merge_base" = "$(git rev-parse HEAD)" ]; then
  echo "SKIP HEAD is the merge base — no committed changes to compare"
  echo "     (this guard is CI-only by design; pass a base to run it locally:"
  echo "      bash scripts/lint-config-guard.sh origin/main)"
  exit 0
fi

range="$merge_base..HEAD"

approval="$(
  git log --format=%B "$range" 2>/dev/null \
    | grep -iE '^Lint-approved-by:[[:space:]]*[^[:space:]]' \
    | tail -1
)"

python3 - "$merge_base" "$approval" <<'PY'
import json, re, subprocess, sys

merge_base, approval = sys.argv[1], sys.argv[2].strip()
problems = []
checked = 0

def show(rev, path):
    try:
        return subprocess.run(
            ["git", "show", f"{rev}:{path}"],
            capture_output=True, text=True, check=True,
        ).stdout
    except subprocess.CalledProcessError:
        return None

NEW = "HEAD"

def count(pattern, text):
    # **MULTILINE, not just DOTALL-free default.** Without `re.M`, `^` anchors at
    # the start of the *string*, so every anchored pattern below matched zero on
    # both sides and the check silently compared 0 to 0. That is the failure
    # mode this guard exists to catch, reproduced inside the guard: a check that
    # runs, reports OK, and looks at nothing. It was found by deleting a
    # self-test row and watching the guard stay green.
    return len(re.findall(pattern, text, re.M))

def grew_in_weakening_direction(path, old, new, description, old_n, new_n):
    """A drop in `old_n`-style counts, or a rise in `new_n`-style counts."""
    if old is None:
        return  # a new file cannot loosen what did not exist
    checked_local[0] += 1
    if new_n > old_n:
        problems.append(
            f"{path}: {description} went from {old_n} to {new_n}. "
            f"Commit with `Lint-approved-by: <name>` if this is intended."
        )

checked_local = [0]

# ---- rule-registry.json: the canary surface -----------------------------
path = "review/rule-registry.json"
old, new = show(merge_base, path), show(NEW, path)
if old is not None and new is not None:
    try:
        o, n = json.loads(old), json.loads(new)
    except Exception as exc:
        print(f"FAIL {path} is not valid JSON on one side: {exc}")
        raise SystemExit(2)
    checked_local[0] += 1
    if len(n["rules"]) < len(o["rules"]):
        problems.append(
            f"{path}: rule count dropped {len(o['rules'])} -> {len(n['rules'])}"
        )
    old_canaries = {
        r["id"]: len(r.get("canaries", [])) for r in o["rules"]
    }
    for r in n["rules"]:
        before = old_canaries.get(r["id"])
        if before is None:
            continue
        after = len(r.get("canaries", []))
        if after < before:
            problems.append(
                f"{path}: {r['id']} canaries dropped {before} -> {after}"
            )
    # removals of the guard-oriented buckets
    for bucket in ("falsePositive", "knownLimit"):
        old_total = sum(len(r.get(bucket, [])) for r in o["rules"])
        new_total = sum(len(r.get(bucket, [])) for r in n["rules"])
        if new_total < old_total:
            problems.append(
                f"{path}: {bucket} entries dropped {old_total} -> {new_total}"
            )

# ---- ReviewConfig.elm: the rule set and the silence list ----------------
path = "review/src/ReviewConfig.elm"
old, new = show(merge_base, path), show(NEW, path)
if old is not None and new is not None:
    checked_local[0] += 1
    # Count *rule entries*, not the word `Rule`. The previous pattern was
    # `\bRule\b`, which only matched the import alias, the silencing helper and
    # the `List Rule` annotation — so deleting `, Factory.NoDeadMessage.rule`
    # from `config` left the count unchanged and the check reported OK. A count
    # that cannot move when the thing it counts is removed is the proxy failure
    # mode, here inside the guard itself.
    old_config = count(r"\.rule\b", old)
    new_config = count(r"\.rule\b", new)
    if new_config < old_config:
        problems.append(
            f"{path}: rule entries dropped {old_config} -> {new_config}"
        )
    old_req = count(r'"Factory\.[A-Za-z0-9_.]+"', old)
    new_req = count(r'"Factory\.[A-Za-z0-9_.]+"', new)
    if new_req < old_req:
        problems.append(
            f"{path}: requiredRuleIds dropped {old_req} -> {new_req}"
        )
    # Count the *entries in the list*, not the call site. The previous pattern
    # counted `ignoreErrorsForDirectories`, which appears exactly once no matter
    # how many directories are silenced — so adding `"src/Page"` to the list
    # passed this check silently. Check 5 in `verify.sh` does catch that entry
    # (it is inside a source directory), which is why this was survivable; a
    # *generated-looking* directory added alongside it would not have been.
    def ignored_entries(text):
        # The list body only: from `ignoredDirectories =` to the closing `]`.
        # Splitting on the assignment and then cutting at the first `]` keeps the
        # regex off `config`, whose entries are not quoted strings for ignore
        # purposes.
        if "ignoredDirectories =" not in text:
            return 0
        body = text.split("ignoredDirectories =", 1)[1].split("]", 1)[0]
        return count(r'"[^"]+"', body)

    old_ignored = ignored_entries(old)
    new_ignored = ignored_entries(new)
    if new_ignored > old_ignored:
        problems.append(
            f"{path}: ignoredDirectories grew from {old_ignored} to {new_ignored} entries"
        )

# ---- rendered-types.json: renderer triage -------------------------------
path = "review/rendered-types.json"
old, new = show(merge_base, path), show(NEW, path)
if old is not None and new is not None:
    try:
        o, n = json.loads(old), json.loads(new)
    except Exception as exc:
        print(f"FAIL {path} is not valid JSON on one side: {exc}")
        raise SystemExit(2)
    checked_local[0] += 1
    # A bucket only counts as loosened if the *previous* file declared it. That
    # keeps a one-time schema change (introducing `nonRendering`, say) from
    # reading as a hundred entries appearing at once, while a genuine removal or
    # re-triage inside an existing bucket still trips.
    for key in ("ui", "svg", "html", "renderedTypes"):
        if key not in o:
            continue
        before, after = set(o.get(key, [])), set(n.get(key, []))
        if after < before:
            problems.append(
                f"{path}: {key} dropped {sorted(before - after)}"
            )
    if "nonRendering" in o:
        before, after = set(o.get("nonRendering", [])), set(n.get("nonRendering", []))
        if after > before:
            problems.append(
                f"{path}: nonRendering gained {sorted(after - before)} — a renderer "
                f"re-triaged as non-rendering is how the declaration goes vacuous"
            )

# ---- scripts/self-test.sh: the evasion table ----------------------------
#
# The self-test table *is* the documentation of what the gate catches, so a
# deleted row is a quietly weakened gate: the remaining rows still pass, the
# suite is still green, and the evasion it no longer exercises is now
# indistinguishable from one the gate catches. Counting rows here makes removal
# a reviewed act, the same as deleting a rule.
path = "scripts/self-test.sh"
old, new = show(merge_base, path), show(NEW, path)
if old is not None and new is not None:
    checked_local[0] += 1
    old_rows = count(r"^run_one \\$", old)
    new_rows = count(r"^run_one \\$", new)
    if new_rows < old_rows:
        problems.append(
            f"{path}: self-test evasions dropped {old_rows} -> {new_rows}"
        )

# ---- scripts/verify.sh: the check count ---------------------------------
#
# Same reasoning for the gate itself. Removing a whole check leaves a script
# that still exits 0 on everything the remaining checks ask about. The count is
# `note "N.` headings, which is how the gate names its checks; a check merged
# into another must still raise this number or be approved.
path = "scripts/verify.sh"
old, new = show(merge_base, path), show(NEW, path)
if old is not None and new is not None:
    checked_local[0] += 1
    old_checks = count(r'^note "[0-9]+\.', old)
    new_checks = count(r'^note "[0-9]+\.', new)
    if new_checks < old_checks:
        problems.append(
            f"{path}: gate checks dropped {old_checks} -> {new_checks}"
        )

# ---- elm.json: dependencies the triage is checked against ---------------
path = "elm.json"
old, new = show(merge_base, path), show(NEW, path)
if old is not None and new is not None:
    try:
        o, n = json.loads(old), json.loads(new)
    except Exception:
        o = n = None
    if o and n:
        checked_local[0] += 1
        before = set(o.get("dependencies", {}).get("direct", {}))
        after = set(n.get("dependencies", {}).get("direct", {}))
        if before - after:
            problems.append(
                f"{path}: direct dependencies removed {sorted(before - after)}"
            )

if problems and not approval:
    print("FAIL the guard surface was weakened without approval:")
    for p in problems:
        print("  - " + p)
    print()
    print("If this is intended, amend or add a commit with the trailer:")
    print("    Lint-approved-by: <your name or handle>")
    print()
    print("If it is not intended, restore the removed rule/canary/triage entry.")
    raise SystemExit(1)

if problems:
    print(f"OK loosening approved by `{approval}`")
    for p in problems:
        print("  noted: " + p)
    raise SystemExit(0)

print(f"OK no loosening across {checked_local[0]} guard file(s) since {merge_base[:8]}")
PY
