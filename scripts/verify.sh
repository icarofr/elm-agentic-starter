#!/usr/bin/env bash
# Gate self-verification.
#
# Nineteen checks, numbered 0-18. Each one exists because something ordinary got
# past the gate without it.
#
# **This header deliberately does not reproduce the list.** `docs/GATE.md` is the
# authoritative one, a row per check with the failure it prevents, and check 14
# keeps its pointers resolving. A second copy here is a cache: this one claimed
# "Ten checks", listed twelve, and nineteen actually ran before anyone noticed —
# the same failure mode the CI workflow's comment describes. The stage names
# printed below are the index.
#
# Exit codes: 0 pass, 1 failure.

set -uo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
START_MS=$(python3 -c 'import time;print(int(time.time()*1000))')

fail=0
note() { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$*"; fail=1; }

REVIEW=(npx --yes elm-review)
ELM=(npx --yes elm)

required=$(
  awk '/^requiredRuleIds/,/^\]/' "$ROOT/review/src/ReviewConfig.elm" \
    | grep -o '"[A-Za-z0-9_.]*"' | tr -d '"'
)

# --------------------------------------- 0. generate the framework's entry point
note "0. The framework's generated code exists"

# **A fresh clone used to fail check 1, falsely.**
#
# `.elm-pages/` is gitignored (it is generated), and `elm.json` lists it as a
# source directory. Check 1 lints `app/`, and `NoUnused.Modules` resolves imports
# against every source directory — including `.elm-pages/Main.elm`, the only
# module that *uses* `app/Route/**`, `app/Api.elm` and `app/Site.elm`. On a tree
# where nothing had built yet, those readings were "never used".
#
# The result was a gate that passed in a warm working copy and failed in CI and
# on `git clone`: `npm run verify` reported 15 findings that were artifacts of a
# missing generated file, not of the product. A check whose verdict depends on
# build leftovers is not a check.
#
# `elm-pages gen` writes the same modules `build` does, in about a second, so the
# gate materialises them before it judges anything. This also keeps checks 1 and
# 7 consistent: 7 builds from the same sources gen just produced.
#
# Fail-closed: if gen cannot produce `.elm-pages/Main.elm`, stop rather than let
# check 1 hand down a verdict on an incomplete program.
if npx --yes elm-pages gen >"$ROOT/.verify-gen.log" 2>&1 && [ -f "$ROOT/.elm-pages/Main.elm" ]; then
  ok "elm-pages gen produced .elm-pages/Main.elm"
else
  bad "elm-pages gen did not produce .elm-pages/Main.elm (see .verify-gen.log)"
  sed -n '1,12p' "$ROOT/.verify-gen.log" | while IFS= read -r line; do printf '    %s\n' "$line"; done
fi
rm -f "$ROOT/.verify-gen.log"

# **The typed Tailwind API is generated code too, and it must exist before the
# gate reads a single Elm file.**
#
# `.elm-tailwind/` is gitignored and listed in `elm.json`'s `source-directories`,
# so on a fresh clone the tree does not compile until it has been generated:
# `import Tailwind` is a MODULE NOT FOUND, and checks 1, 3, 4, 10 and 11b all
# fail for a reason that has nothing to do with the code under test.
#
# This is the same lesson as `elm-pages gen` above, one layer down, and it was
# found the same way — by cloning. Generating it here means a fresh checkout and
# a warm working copy produce the same verdict, which is the only property that
# makes a gate worth trusting.
#
# Order matters: `gen` writes `.elm-tailwind/Tailwind.elm` *and* the safelist
# Tailwind consumes, so it must precede every compile and every CSS check.
if npx --yes elm-tailwind-classes gen >"$ROOT/.verify-tw.log" 2>&1 && [ -f "$ROOT/.elm-tailwind/Tailwind.elm" ]; then
  ok "elm-tailwind-classes gen produced .elm-tailwind/Tailwind.elm"
else
  bad "elm-tailwind-classes gen did not produce .elm-tailwind/Tailwind.elm (see .verify-tw.log)"
  sed -n '1,12p' "$ROOT/.verify-tw.log" | while IFS= read -r line; do printf '    %s\n' "$line"; done
fi
rm -f "$ROOT/.verify-tw.log"

# The canary project imports the same generated API, because one of its
# violations is a *computed* class — which cannot be written without the types.
# It is a separate elm.json, so it needs its own copy. Same rule as above: the
# tree under test must compile on a clone that has never built.
if cp -R "$ROOT/.elm-tailwind/." "$ROOT/canary/.elm-tailwind/" 2>/dev/null && [ -f "$ROOT/canary/.elm-tailwind/Tailwind.elm" ]; then
  ok "the canary project has the generated Tailwind API"
else
  bad "the canary project has no .elm-tailwind/Tailwind.elm, so check 3 cannot compile it"
fi

# ------------------------------------------------- 1. the real app passes too
note "1. The application itself passes the rules"

# **This is the check the gate was missing.**
#
# Checks 3 and 4 prove the rules *fire* on deliberately-bad files in `canary/`.
# That is a statement about the rules. It is not a statement about the product:
# every earlier version of this script ran `elm-review` only inside `canary/`, so
# a nested component or a raw style in `src/` passed `verify` with exit 0.
#
# An agent could compile `Html.div [ Html.Attributes.style ... ]` into
# `src/Page/Account.elm`, watch `elm make` and `elm-format` pass, and see the gate
# go green. The thesis of this repo is "the rules are machine-checked"; this check
# is what makes that true of the application rather than only of the canaries.
#
# Zero findings required. Every rule in `config` applies to `src/` and `app/`.
#
# **The verdict is taken from the JSON report, never from the exit code.**
# `elm-review suppress` writes `review/suppressed/*.json` and then exits 0 while
# the violations still exist. The JSON report does not honour suppressions, so it
# is the honest source; an exit-code verdict would print PASS on a suppressed
# tree. An earlier version printed both and they disagreed.
app_report="$ROOT/.verify-app-report.json"
( cd "$ROOT" && "${REVIEW[@]}" --config review --report json > "$app_report" 2>/dev/null )

app_verdict=$(python3 - "$app_report" <<'PY'
import json, sys, collections

try:
    report = json.load(open(sys.argv[1]))
except Exception as exc:
    print(f"FAIL could not parse application review report: {exc}")
    raise SystemExit

by_rule = collections.Counter()
for entry in report.get("errors", []):
    for err in entry.get("errors", []):
        by_rule[err["rule"]] += 1

if not by_rule:
    print("OK application code passes every rule")
else:
    # **The message, not only the count.** A rollup says which rule fired; it
    # does not say what it saw, so a self-test row could only pin the rule name —
    # which the same rule prints for a *different* finding, and which a row that
    # mutated the wrong thing could satisfy by accident. Two lines per rule: the
    # count (which the lint ratchet also reads) and each message indented under
    # it, so the failure explains itself and a row can assert wording only this
    # rule can produce.
    for rule, n in sorted(by_rule.items()):
        print(f"FAIL {rule} reports {n} finding(s) in src/ or app/")
        for entry in report.get("errors", []):
            for err in entry.get("errors", []):
                if err["rule"] == rule:
                    where = entry["path"].split("/")[-1]
                    print(f"    {where}: {err['message']}")
PY
)

printf '%s\n' "$app_verdict" | while IFS= read -r line; do
  case "$line" in
    OK\ *) ok "${line#OK }" ;;
    FAIL\ *) bad "${line#FAIL }" ;;
    *) [ -n "$line" ] && printf '    %s\n' "$line" ;;
  esac
done
case "$app_verdict" in *FAIL*) fail=1 ;; esac
rm -f "$app_report"

# -------------------------------- 2..4. the rule set verifies itself

# Everything below is derived from `review/rule-registry.json`.
#
# The lesson (notes repo finding 08, and ticket 01 of the map): the gate used to
# hold THREE hand-maintained lists that had to agree — `requiredRuleIds` in
# ReviewConfig, the `expectations` map in check 3, and the `check_removal` calls
# in check 4. Adding a rule meant editing all three, and forgetting one left a
# rule that was registered but never observed firing. A registered-but-inert rule
# passed the gate.
#
# Now there is one registry. The gate derives:
#   2. registration  — every registry id is in `requiredRuleIds` AND in `config`
#   3. coverage      — every Factory rule module on disk is in the registry
#   4. firing        — every canary fires its own rule
#   5. false positives — every `falsePositive` file is clean of Factory reports
#   6. removal       — removing a rule silences *that* rule's canary, specifically
#
# A rule with no canary cannot be registered, because a canary is mandatory.

note "2. The rule registry is complete and every rule is registered"

registry_check=$(python3 - "$ROOT" <<'PY'
import glob, json, os, re, sys

root = sys.argv[1]
reg = json.load(open(os.path.join(root, "review/rule-registry.json")))
rules = reg["rules"]
problems = []

# ---- (a) every rule module on disk is registered ------------------------
on_disk = sorted(
    "Factory." + os.path.basename(p)[:-4]
    for p in glob.glob(os.path.join(root, "review/src/Factory/*.elm"))
    if os.path.basename(p) not in ("Types.elm",)
)
registered = sorted(r["module"] for r in rules)
for m in on_disk:
    if m not in registered:
        problems.append(
            f"{m} exists in review/src/Factory but is NOT in rule-registry.json — "
            f"a rule with no canary never proves it fires"
        )
for m in registered:
    if m not in on_disk:
        problems.append(f"{m} is registered but there is no such rule module")

# ---- (b) every registered rule is in config + requiredRuleIds -----------
config = open(os.path.join(root, "review/src/ReviewConfig.elm")).read()
for r in rules:
    if f"{r['module']}.rule" not in config:
        problems.append(f"{r['id']} is registered but not added to ReviewConfig.config")
    if f'"{r["id"]}"' not in config:
        problems.append(f"{r['id']} is registered but missing from requiredRuleIds")

# ---- (c) every canary file exists --------------------------------------
for r in rules:
    if not r.get("canaries"):
        problems.append(f"{r['id']} has NO canary — it cannot be shown to fire")
    for c in r.get("canaries", []):
        if not os.path.exists(os.path.join(root, "canary", c)):
            problems.append(f"{r['id']} names canary {c}, which does not exist")
    for f in r.get("falsePositive", []):
        if not os.path.exists(os.path.join(root, "canary", f)):
            problems.append(f"{r['id']} names falsePositive {f}, which does not exist")

if problems:
    for p in problems:
        print("FAIL " + p)
    raise SystemExit(1)
print(f"OK {len(rules)} rules are registered, and a canary exists for each")
PY
)
case "$registry_check" in
  OK*)   ok "${registry_check#OK }" ;;
  FAIL*) bad "${registry_check#FAIL }"; fail=1 ;;
  *)     bad "registry check produced no verdict"; fail=1 ;;
esac

# Registration is proven by asking elm-review, which reads the *compiled* config.
# Grepping the manifest would match the manifest itself.
#
# **One invocation, not one per rule.** This loop used to spawn `elm-review`
# once per registered rule — 12 processes, 4.3s of a 19s gate, almost all of it
# starting Elm and compiling the review config to answer a question that does not
# depend on the answer. `--rules` accepts a comma-separated list, and an unknown
# name is reported *by name* even in a batch:
#
#   - Factory.DoesNotExist. Did you mean: ...
#
# So the precision this check exists for survives, at a twelfth of the cost.
# Measured: 12 spawns 4.3s, one spawn 0.36s.
rule_list=$(printf '%s\n' $required | paste -sd, -)
filter_out=$(
  cd "$ROOT"
  "${REVIEW[@]}" --config review --rules "$rule_list" 2>&1
)
if echo "$filter_out" | grep -q "UNKNOWN FILTERED RULE"; then
  # Name every missing rule, so a red gate prints the fix rather than the hint
  # to go and find it.
  echo "$filter_out" | grep -E "^  - Factory\." | sed 's/^  - /    /' | while IFS= read -r line; do
    bad "manifest lists a rule that is NOT registered in ReviewConfig.config:$line"
  done
elif echo "$filter_out" | grep -q "CONFIGURATION COMPILATION ERROR"; then
  bad "review config failed to compile"
else
  ok "$(echo "$required" | wc -l | tr -d ' ') rules are registered"
fi

# ----------------------------------------------------- 3. canaries fire
note "3. Every canary fires its own rule, and none false-positives"

json_path="$ROOT/canary/review-report.json"
( cd "$ROOT/canary" && "${REVIEW[@]}" --config "$ROOT/review" --report json > "$json_path" 2>/dev/null )
canary_exit=$?

if [ "$canary_exit" = "0" ]; then
  bad "canary passed review — the rules no longer catch the violations"
  fail=1
else
  ok "canary fails review, as it must"
fi

verdict=$(python3 - "$json_path" "$ROOT/review/rule-registry.json" <<'PY'
import json, sys, collections

report = json.load(open(sys.argv[1]))
reg = json.load(open(sys.argv[2]))

by_file = collections.defaultdict(set)
for entry in report.get("errors", []):
    for err in entry.get("errors", []):
        by_file[entry["path"]].add(err["rule"])

failures = []
for r in reg["rules"]:
    rule = r["id"]
    for path in r.get("canaries", []):
        if rule not in by_file.get(path, set()):
            failures.append(
                f"{rule} did NOT fire on {path} (saw: {sorted(by_file.get(path, set()))})"
            )
        else:
            print(f"OK {rule} fires on {path}")
    for path in r.get("falsePositive", []):
        factory = [x for x in by_file.get(path, set()) if x.startswith("Factory.")]
        if factory:
            failures.append(f"{path} reports {sorted(factory)} — false positive")
        else:
            print(f"OK {path} is clean of factory errors ({rule})")
    for path in r.get("knownLimit", []):
        if rule in by_file.get(path, set()):
            failures.append(
                f"{rule} fired on {path}, which is a recorded knownLimit — the "
                f"limitation is documented as accepted; either the rule got "
                f"stronger (move the case to canaries) or this registry is stale"
            )
        else:
            print(f"OK {rule} does not fire on {path} (recorded limit)")

for f in failures:
    print("FAIL " + f)
sys.exit(1 if failures else 0)
PY
)
printf '%s\n' "$verdict" | while IFS= read -r line; do
  case "$line" in
    OK\ *) ok "${line#OK }" ;;
    FAIL\ *) bad "${line#FAIL }" ;;
    *) [ -n "$line" ] && printf '    %s\n' "$line" ;;
  esac
done
case "$verdict" in *FAIL*) fail=1 ;; esac

# ---------------------------------------------------- 4. rule removal is loud
note "4. Removing any registered rule breaks the build, for its own reason"

# Assert the failure names the rule's own violation. A check that only asks
# "did review fail?" passes on unrelated noise — the previous version removed
# NoChildMessage and succeeded because NoUnused.* was failing instead.
# One removal check per registered rule, taking that rule's FIRST canary.
#
# **The removals are independent and were run in series.** Each one copies the
# review config, deletes a single rule, and asks `elm-review` what still fires in
# the canary. No run reads another's output or writes shared state — the only
# shared thing was the patience of whoever waited for 12 sequential spawns.
#
# Measured on 10 cores: 12 in series 5.5s, 12 in parallel 1.35s. The cap keeps a
# 2-core runner from oversubscribing into something slower than the series it
# replaced, and results are collected per rule so a failure still names exactly
# which rule removal did nothing.
removal_plan=$(
  python3 - "$ROOT/review/rule-registry.json" <<'PY2'
import json, sys
for r in json.load(open(sys.argv[1]))["rules"]:
    print(f"{r['module']}|{r['canaries'][0]}|{r['id']}")
PY2
)

removal_results="$ROOT/.verify-removal"
mkdir -p "$removal_results"

check_removal() {
  local rule_module="$1" violation_file="$2" violation_rule="$3"
  local tmp
  tmp="$(mktemp -d)"
  cp -R "$ROOT/review" "$tmp/review"

  python3 - "$tmp/review/src/ReviewConfig.elm" "$rule_module" <<'PY2'
import sys
path, module = sys.argv[1], sys.argv[2]
src = open(path).read()
src = src.replace(f"        , {module}.rule\n", "")
src = src.replace(f"import {module}\n", "")
open(path, "w").write(src)
PY2

  # **The copy of `canary/` must exclude `elm-stuff`, or the removal is invisible.**
  #
  # `elm-review` memoises two things there, and both are keyed to a config this
  # check has just changed:
  #
  #   * `.../elm-review/cli/*/result-cache/<hash>/<Rule>-<n>.json` — per-rule
  #     findings. Remove a rule from the config and it returns the cached
  #     findings for a rule that no longer exists: the rule "still fired after
  #     being removed", so this check reported that every removal did nothing.
  #   * `.../build-project/review-project/elm-stuff/ReviewConfig.elmo` — the
  #     *compiled* config, which is the one the run actually uses.
  #
  # Measured on `Factory.NoComment`: with the cache, 4 findings for a rule that
  # had been deleted; with `canary/elm-stuff` excluded, 0. Every rule showed the
  # same shape, which is why this looked like "the removal did nothing" rather
  # than "the cache answered".
  #
  # Sharing the cache is not an option: parallel workers would race it, and the
  # verdict has to belong to the run that asked for it. Rebuilding it per worker
  # is the cost of the check meaning what it says.
  local sandbox
  sandbox="$(mktemp -d)"
  rsync -a --exclude 'elm-stuff' "$ROOT/canary"/ "$sandbox/canary"/

  local out
  out="$(
    cd "$sandbox/canary" 2>/dev/null && "${REVIEW[@]}" --config "$tmp/review" --report json 2>/dev/null
  )"
  rm -rf "$sandbox"
  rm -rf "$tmp"

  # Write the verdict to a per-rule file: the parallel workers cannot share
  # variables, and a shared `fail` set inside a subshell would be lost.
  printf '%s' "$out" | python3 -c "
import json,sys
try: r=json.load(sys.stdin)
except Exception: print('PARSE'); raise SystemExit
for e in r.get('errors',[]):
    if e['path']=='$violation_file':
        for err in e['errors']:
            if err['rule']=='$violation_rule':
                print('HIT'); raise SystemExit
print('MISS')
" > "$removal_results/$violation_rule"
}
export -f check_removal 2>/dev/null || true

jobs_cap=$(( $(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4) ))
[ "$jobs_cap" -gt 8 ] && jobs_cap=8

# **A herestring, not a pipe.**
#
# `printf ... | while ...` runs the loop in a *subshell*, so the background jobs
# it starts belong to that subshell. The `wait` below then sees no jobs of its
# own, returns immediately, and the collection loop races the workers — the
# first version of this printed "could not evaluate removal (no result)" for
# whatever four rules were still running. A herestring keeps the loop in this
# shell, so `wait` waits for what it started.
while IFS='|' read -r module canary file_id; do
  [ -z "$module" ] && continue
  while [ "$(jobs -rp | wc -l)" -ge "$jobs_cap" ]; do
    wait -n 2>/dev/null || sleep 0.05
  done
  ( check_removal "$module" "$canary" "$file_id" ) &
done <<< "$removal_plan"
wait

while IFS='|' read -r module canary file_id; do
  [ -z "$module" ] && continue
  found=$(cat "$removal_results/$file_id" 2>/dev/null)
  case "$found" in
    HIT)  bad "$file_id still fired after removing $module — the rule removal did nothing" ;;
    MISS) ok "removing $module silences $file_id on $canary" ;;
    *)    bad "could not evaluate removal of $module (${found:-no result})" ;;
  esac
done <<< "$removal_plan"
rm -rf "$removal_results"

# --------------------------------------------------------------- 5. declared UI
note "5. Declared UI, and no ignored application directory"

ui_check=$(python3 - <<'PY'
import glob, json, re, sys

try:
    elm = json.load(open("elm.json"))
    decl = json.load(open("review/rendered-types.json"))
except Exception as exc:
    print("FAIL could not read manifests:", exc); raise SystemExit

direct = elm.get("dependencies", {}).get("direct", {})
sources = elm.get("source-directories", [])

# ---- the installed set, from every manifest ----------------------------
#
# "Installed" is not just elm.json direct dependencies. Indirect
# dependencies are real packages, test-dependencies are real packages, and
# `review/elm.json` is a separate project whose packages appear in no other
# manifest. A triage check that saw only `direct` could not notice a phantom
# entry, which is exactly the drift this check exists to catch.
def all_installed():
    names = set()
    for key in ("dependencies", "test-dependencies"):
        section = elm.get(key, {})
        for bucket in ("direct", "indirect"):
            names.update(section.get(bucket, {}).keys())
    try:
        rev = json.load(open("review/elm.json"))
    except Exception:
        rev = {}
    for key in ("dependencies", "test-dependencies"):
        section = rev.get(key, {})
        for bucket in ("direct", "indirect"):
            names.update(section.get(bucket, {}).keys())
    return names

installed = all_installed()


# ---- ignored-directory guard -------------------------------------------
#
# `ignoredDirectories` silences *every* rule across a path. Adding `src/Page`
# there turned the whole gate green with all architecture rules off in the one
# directory that holds every page — one line, no canary trips, plausible to an
# agent ("silencing a false positive").
#
# The rule enforced here: an ignored path may not live inside a source
# directory unless it is named in `generatedOutput`. Generated output is a
# short, reviewable list; anything else is application code being silenced.
generated = set(decl.get("generatedOutput", []))

# Read the *real* list from ReviewConfig.elm, not a copy. A mirror can drift,
# and a guard that checks a stale copy is the same trap as checking a manifest
# against itself. Parsing the compiled source is the honest source of truth.
config_src = open("review/src/ReviewConfig.elm").read()
m = re.search(
    r"ignoredDirectories\s*:\s*List String\s*\nignoredDirectories\s*=\s*\[(.*?)\]",
    config_src,
    re.S,
)
ignored = re.findall(r'"([^"]*)"', m.group(1)) if m else []

problems = []
if m is None:
    problems.append("could not find ignoredDirectories in ReviewConfig.elm")

# A binding is not the only way to silence a directory. `Rule.ignoreErrorsForFiles`
# skips individual files, and `Rule.ignoreErrorsForDirectories [ "src/Page" ]`
# inline in `config` never touches the `ignoredDirectories` binding at all. Both
# were unguarded by the binding-only check, so they are refused outright: the one
# declared list is the single place silencing may be expressed.
if "ignoreErrorsForFiles" in config_src:
    problems.append(
        "ReviewConfig.elm uses Rule.ignoreErrorsForFiles — per-file silencing is "
        "not reviewable; fix the code or widen `ignoredDirectories` with a reason"
    )

if config_src.count("ignoreErrorsForDirectories") != 1:
    problems.append(
        "ReviewConfig.elm must call Rule.ignoreErrorsForDirectories exactly "
        "once, on the `ignoredDirectories` binding — silencing must go through "
        "the single declared list so the guard can see it"
    )

# Any other string literal naming a source directory is a silencing attempt that
# bypasses the binding (an inline list, a second config, a helper).
for literal in set(re.findall(r'"([^"]*)"', config_src)):
    if literal in generated:
        continue
    for s in sources:
        root = s.rstrip("/")
        if literal == root or literal.startswith(root + "/"):
            problems.append(
                f"ReviewConfig.elm names `{literal}`, which is inside source "
                f"directory `{s}` — application code may only be silenced by a "
                f"`generatedOutput` entry"
            )

for d in ignored:
    if d in generated:
        continue
    for s in sources:
        root = s.rstrip("/")
        if d == root or d.startswith(root + "/"):
            problems.append(
                f"ignoredDirectories entry `{d}` is inside source directory "
                f"`{s}` and is not in generatedOutput — this silences the rules "
                f"on application code"
            )

# ---- rendered-type declarations ----------------------------------------
#
# Every package that can declare a rendered type must be declared. This map is
# necessarily incomplete — deciding "does this package render?" needs its
# exposed types, which elm-review cannot read from a dependency. So the map is
# a declaration, and the check enforces the declaration is complete for the
# packages it knows.
rendering_packages = decl.get("renderingPackages", {})
declared_pkgs = set(decl.get("ui", [])) | set(decl.get("svg", [])) | set(decl.get("html", []))
triaged = decl.get("nonRendering", [])

for pkg in direct:
    expects = rendering_packages.get(pkg)
    if expects is not None and pkg not in declared_pkgs:
        problems.append(f"{pkg} declares {expects} but is not in rendered-types.json")

# ---- triage requirement: every *direct* package is accounted for -------
#
# A renderer missing from `renderingPackages` (e.g. elm-explorations/markdown)
# used to pass silently. Requiring every *direct* dependency to appear
# *somewhere* — as a renderer, or in an explicit `nonRendering` list — turns a
# silent hole into a one-line decision in the same diff.
#
# Indirect dependencies are deliberately excluded: a package you cannot import
# cannot be called from a view, so it can never be a renderer you use by
# accident. Triaging them would be a list nobody could ever act on.
for pkg in direct:
    if pkg in declared_pkgs or pkg in triaged or pkg in rendering_packages:
        continue
    problems.append(
        f"{pkg} is a direct dependency but is not triaged: add it to "
        f"renderingPackages with its rendered type, or to nonRendering if it "
        f"cannot render"
    )

# ---- and the reverse: no phantom declarations --------------------------
#
# This is the half that was missing, and it was not theoretical: the manifest
# named `mdgriffith/elm-ui` and `Element` while elm-ui was not installed, and it
# named `terezka/charts`, `elm-explorations/markdown`, and `lamdera/lamdera`
# which are not dependencies either. A declaration that names an absent package
# is a claim the check can never test — the same "guarantee covering nothing"
# the whole repo is against.
for pkg in sorted(declared_pkgs | set(rendering_packages)):
    if pkg not in installed:
        problems.append(
            f"{pkg} is declared in rendered-types.json but is NOT installed — "
            f"a phantom renderer declaration protects nothing. Install it, or "
            f"remove the declaration"
        )

for pkg in triaged:
    if pkg not in installed:
        problems.append(
            f"{pkg} is in nonRendering but is NOT installed — remove the "
            f"stale triage entry"
        )

# ---- a package cannot be both a renderer and non-rendering -------------
#
# `rendered-types.json` said `mdgriffith/elm-ui` was a renderer (in
# `renderingPackages`, `ui`, and `renderedTypes`) **and** listed it in
# `nonRendering`. Both statements cannot be true, and no check looked at the
# intersection: the triage loop accepted any membership, and the phantom loop
# only asked whether the package was installed.
#
# The consequence is not cosmetic. `nonRendering` is what a reviewer reads to
# decide "can this package produce UI I must classify?" — and it said elm-ui
# could not, while `renderingPackages` said it produced `Element`. An agent
# following the file could triage a real renderer as harmless by copying the
# existing entry.
contradictions = sorted(set(triaged) & (declared_pkgs | set(rendering_packages)))
for pkg in contradictions:
    problems.append(
        f"{pkg} is listed in nonRendering AND as a renderer — one of the two "
        f"entries is wrong, and either way the file contradicts itself"
    )

# ---- rendered type names must be producible ----------------------------
#
# `renderedTypes` / `foreignRenderTypeNames` name types the rules special-case.
# A name whose package is absent is dead weight in the classifier.
uninstallable_types = {
    # rendered type name -> package that must be installed for it to exist
    "Html": "elm/html",
    "Attribute": "elm/html",
    "Svg": "elm/svg",
    "Element": "mdgriffith/elm-ui",
}
for name in decl.get("renderedTypes", []):
    owner = uninstallable_types.get(name)
    if owner is not None and owner not in installed:
        problems.append(
            f"renderedTypes names `{name}`, but its package `{owner}` is not "
            f"installed — the classifier would special-case a type nothing can "
            f"produce"
        )

# The JSON must agree with the compiled Set in the rule.
src = open("review/src/Factory/Types.elm").read()
m = re.search(r"foreignRenderTypeNames\s*=\s*Set\.fromList\s*\[(.*?)\]", src, re.S)
if not m:
    problems.append("could not find foreignRenderTypeNames in Types.elm")
else:
    in_source = set(re.findall(r'"([A-Za-z0-9_.]+)"', m.group(1)))
    in_json = set(decl.get("renderedTypes", []))
    if in_source != in_json:
        problems.append(
            f"foreignRenderTypeNames differs from rendered-types.json: "
            f"source-only={sorted(in_source - in_json)} json-only={sorted(in_json - in_source)}"
        )

if problems:
    for p in problems:
        print("FAIL " + p)
    raise SystemExit
print("OK rendered types triaged, and no application directory is ignored")
PY
)
case "$ui_check" in
  OK*)  ok "${ui_check#OK }" ;;
  FAIL*) bad "${ui_check#FAIL }" ;;
  *)    bad "rendered-type check produced no verdict" ;;
esac

# ------------------------------------------------------- 6. metadata assets
note "6. Metadata asset paths resolve"

# The starter pointed `og:image` at `images/icon-png.png` while `public/` had
# only a favicon. Nothing failed: elm-pages does not resolve these paths, and the
# 404 is only visible to a crawler. Extract every `[ "a", "b" ] |> UrlPath.join`
# path from the route modules and require it on disk.
asset_check=$(python3 - <<'PY'
import glob, re, os, sys

missing = []
for path in glob.glob("app/**/*.elm", recursive=True):
    src = open(path).read()
    for m in re.finditer(r'\[\s*((?:"[^"]*"\s*,?\s*)+)\]\s*\n?\s*\|>\s*UrlPath\.join', src):
        parts = re.findall(r'"([^"]*)"', m.group(1))
        rel = "/".join(p for p in parts if p)
        if rel and not os.path.exists(os.path.join("public", rel)):
            missing.append(f"{path}: references public/{rel}, which does not exist")

if missing:
    for m in missing:
        print("FAIL " + m)
    raise SystemExit
print("OK every UrlPath asset reference exists in public/")
PY
)
case "$asset_check" in
  OK*)  ok "${asset_check#OK }" ;;
  FAIL*) bad "${asset_check#FAIL }" ;;
  *)    bad "asset check produced no verdict" ;;
esac

# ------------------------------------------------- 7. the app actually builds
note "7. The application builds"

# **This is the hole that made every other check a lie.**
#
# Every earlier version of this gate linted `src/` and `app/`, formatted it, and
# ran unit tests against `tests/` — none of which type-check the *program*.
# `elm-review` parses; `elm-format` prints; `elm-test` compiles `tests/` and the
# modules it imports. None of them compiles `.elm-pages/Main.elm`, the generated
# entry point that wires the routes.
#
# The result was real: `app/Shared.elm` had `shell ... -> View msg` when the
# framework's `SharedTemplate` requires `-> { body : List (Html msg), title :
# String }`, and `app/Effect.elm` was missing the `perform` field that
# `ProgramConfig` requires. `elm-pages build` failed with two type errors while
# `npm run verify` printed "All checks passed." A green gate over an app that
# cannot compile is the exact failure this repo exists to prevent: the check
# covered everything except the product.
#
# So the gate builds. `elm-pages build` is the product's real compile: it
# generates the route modules from `app/Route/**`, type-checks them together with
# the app, and produces `dist/`. If it fails, nothing else matters.
if npx --yes elm-pages build >"$ROOT/.verify-build.log" 2>&1; then
  ok "elm-pages build succeeded"
else
  bad "elm-pages build failed — src/app do not compile together (see .verify-build.log)"
  grep -E "^(-- [A-Z ]+|.*TYPE MISMATCH|.*NAMING ERROR|.*MISSING)" "$ROOT/.verify-build.log" | head -5 | while IFS= read -r line; do
    printf '    %s\n' "$line"
  done
fi
rm -f "$ROOT/.verify-build.log"

# ------------------------------------------------- 8. declared API endpoints serve
note "8. Every declared API route produced a real response"

# `app/Api.elm` declares `/api/orders`. `api-patterns.json` is generated from it,
# and it is a *declaration* — it lists the pattern whether or not anything was
# written to `dist/`.
#
# This was a live bug. The route was first written with
# `ApiRoute.preRender (\_ -> BackendTask.succeed [])`, which registers the pattern
# and emits **no file**: `api-patterns.json` claimed `/api/orders` existed, `dist/`
# contained nothing for it, and Home's load button fetched a 404 in production.
# That is the "declaration covering nothing" failure this repo exists to reject,
# one layer out from the rules.
#
# So the check is not "is it declared" — it is "does the declared path have a body
# on disk, and is it valid JSON". Check 7 already proved the build ran.
api_check=$(python3 - <<'PY'
import json, os, sys

try:
    patterns = json.load(open("dist/api-patterns.json"))
except FileNotFoundError:
    print("FAIL dist/api-patterns.json missing — did the build run?")
    raise SystemExit
except Exception as exc:
    print("FAIL could not parse dist/api-patterns.json:", exc)
    raise SystemExit

problems = []
checked = 0
for entry in patterns:
    # Only static (pre-rendered/single) routes have a predictable file path.
    # A server-rendered route is answered by a function, so there is no file to
    # check; the build's own route config is the evidence for those.
    if entry.get("kind") not in ("prerender", "prerender-with-fallback"):
        continue
    path = "/".join(
        part["value"] for part in entry["pathPattern"] if part["kind"] == "literal"
    )
    if not path:
        continue
    checked += 1
    target = os.path.join("dist", path)
    if not os.path.exists(target):
        problems.append(
            f"/{path} is declared in api-patterns.json but dist/{path} does not exist "
            f"— ApiRoute.preRender with an empty page list generates no file; use "
            f"ApiRoute.single for a route with no dynamic segment"
        )
        continue
    body = open(target).read()
    try:
        json.loads(body)
    except Exception:
        problems.append(f"dist/{path} is not valid JSON: {body[:80]!r}")

if problems:
    for p in problems:
        print("FAIL " + p)
    raise SystemExit
if checked == 0:
    print("OK no static API routes are declared")
else:
    print(f"OK all {checked} declared static API route(s) produced valid JSON on disk")
PY
)
case "$api_check" in
  OK*)  ok "${api_check#OK }" ;;
  FAIL*) bad "${api_check#FAIL }" ;;
  *)    bad "API route check produced no verdict" ;;
esac

# ------------------------------------------------- 9. cited evidence exists
note "9. Every evidence path cited in GUARANTEES.md exists"

# The docs made claims the code had already outgrown: `GUARANTEES.md` described
# `NoRouteState` as an "open gap" after the rule shipped, and cited canary files
# by name. Full prose checking is not possible, but "the evidence you cite
# exists" is — and a citation to a deleted canary is a stale doc wearing a
# verifiable costume.
#
# Every `canary/…` path in GUARANTEES.md must exist, and every `tests/…` path
# must exist. That is the narrow, honest half of ticket 10.
evidence_check=$(python3 - <<'PY'
import os, re, sys

path = "docs/GUARANTEES.md"
try:
    text = open(path).read()
except FileNotFoundError:
    print("FAIL docs/GUARANTEES.md is missing")
    raise SystemExit

problems = []
# Backticked paths beginning with `canary/` or `tests/`, plus bare ones in table
# cells. Deliberately not full prose parsing: only file paths are checked.
cited = set(re.findall(r"`((?:canary|tests)/[A-Za-z0-9_./-]+\.elm)`", text))
# rows like | ... | `Violations/Dead.elm` | are relative to canary/
cited |= {
    os.path.join("canary", p)
    for p in re.findall(r"\|\s*`([A-Za-z0-9_./-]+\.elm)`", text)
    if not p.startswith(("canary/", "tests/", "src/", "app/"))
}

if not cited:
    print("FAIL GUARANTEES.md cites no evidence paths — the doc claims nothing testable")
    raise SystemExit

# Canary citations are written the way `rule-registry.json` writes them —
# `src/Violations/Dead.elm` — so a citation resolves under `canary/` and, if
# absent there, under `canary/src/`. Both are checked before failing, so the doc
# cannot be "right" by pointing at a path the gate never looks at.
for rel in sorted(cited):
    bare = rel[len("canary/"):] if rel.startswith("canary/") else rel
    candidates = [
        rel,
        os.path.join("canary", rel),
        os.path.join("canary", "src", bare),
    ]
    if not any(os.path.exists(c) for c in candidates):
        problems.append(
            f"GUARANTEES.md cites `{rel}`, which exists at none of {candidates}"
        )

if problems:
    for p in problems:
        print("FAIL " + p)
    raise SystemExit
print(f"OK {len(cited)} cited evidence path(s) exist")
PY
)
case "$evidence_check" in
  OK*)  ok "${evidence_check#OK }" ;;
  FAIL*) bad "${evidence_check#FAIL }" ;;
  *)    bad "evidence check produced no verdict" ;;
esac

# ------------------------------------------------------- 10. format and tests
note "10. Format and tests"

if npx --yes elm-format --validate src app tests review/src canary/src >/dev/null 2>&1; then
  ok "elm-format clean"
else
  bad "elm-format found unformatted files (run: npm run format)"
fi

# **Name the failing tests, not just the verdict.** A single "elm-test failed"
# cannot tell one row from another: a mutant that the single-step suite catches
# and one that only `SequenceTest` catches produce identical output. That
# blinded exactly one row, which claimed to prove the sequence suite was load
# bearing while an unanchored `sed` was really being caught by a single-step
# test. Printing the failing test names lets a row assert *which* suite noticed.
if elm_test_out="$(npx --yes elm-test 2>&1)"; then
  ok "elm-test passed"
else
  failed_names="$(printf '%s' "$elm_test_out" | grep -E '^✗ ' | sed 's/^✗ //' | paste -sd '|' - | sed 's/|/, /g')"
  # A compile failure is not a failed test, and calling it one hides which
  # mechanism caught the mutant. `elm make failed` is what a type-level guard
  # produces; a test name is what an assertion produces.
  if printf '%s' "$elm_test_out" | grep -q 'elm make.*failed\|-- TYPE MISMATCH'; then
    bad "elm-test did not compile: the type-level guard fired"
  else
    bad "elm-test failed: ${failed_names:-no test named}"
  fi
fi

# ------------------------------------------------- 11. no hand-written CSS
note "11. Exactly one stylesheet, and it is the sanctioned one"

# **The hole this closes is the repo's own thesis, pointed at itself.**
#
# `Factory.NoRawStyle` is an elm-review rule: it walks Elm syntax. A `.css` file
# is not Elm, so it was invisible to the rule, and the starter shipped one —
# `style.css` at the root, injected into every page by `headTagsTemplate` in
# `elm-pages.config.mjs`. Its single declaration duplicated the body font that
# `Design.Tokens.layout` already sets. Two sources of truth for one decision,
# and the raw one sat outside every rule.
#
# That is the failure mode the three boxes exist to name: a Box 1 claim ("no raw
# CSS") with a non-Elm bypass that no Box 2 check could see. A rule over one
# syntax cannot cover a second syntax; only a check over the tree can.
#
# **The correct count is now one, and it is a named file.**
#
# Moving to Tailwind v4 makes a stylesheet unavoidable: `@theme` registers design
# tokens with Tailwind's engine, and no Elm value compiles to one. So the
# question stopped being "how do we avoid a `.css` file" and became "how do we
# make exactly one legal, and make a second impossible". The answer is a literal
# allowlist of one path. A new stylesheet anywhere else fails here, by name, and
# the failure says which path was added and which one is allowed.
#
# The allowlisted file is also the *only* place `Tw.raw` may appear (check 11c),
# so the two escape hatches — raw CSS and a raw class string — are the same file
# and one review looks at both.
css_check=$(python3 scripts/check-css.py 2>&1)
case "$css_check" in
  OK*)  ok "${css_check#OK }" ;;
  FAIL*) bad "${css_check#FAIL }" ;;
  *)    bad "CSS check produced no verdict" ;;
esac

# ---------------------------------- 11b. every rendered class has a CSS rule
note "11b. Every class the app renders has a rule in the shipped stylesheet"

# **This check exists because the source rule and the output are not the same
# claim, and only this one is what the user sees.**
#
# `Factory.ClassesAreLiteral` proves every class list is written in a form the
# extractor reads. It cannot prove the extractor then produced a rule: a literal
# `Tw.raw "font-size:11.2px"` is perfectly extractable and is not a utility, so
# it lands in the safelist and generates nothing. Nor can the source rule see
# the theme: `Tw.bg_simple Theme.missing` does not compile, but `Tw.raw
# "bg-missing"` does, and Tailwind silently emits no rule for an unknown name.
#
# So this parses the *built* output the way a browser does — rule selectors,
# unescaped — and requires both directions. The first version of this check in a
# sibling repo did a substring test (`".border" not in css`) and passed a
# stylesheet with `.border` deleted, because `.border-t` contains it. Exact
# token matching is not fastidiousness; it is the difference between the check
# and its own failure mode.
if [ -f "$ROOT/dist/index.html" ]; then
  classes_check=$(python3 "$ROOT/scripts/check-classes-rendered.py" --dist "$ROOT/dist" 2>&1)
  case "$classes_check" in
    OK*)  ok "${classes_check#OK }" ;;
    FAIL*)
      printf '%s\n' "$classes_check" | while IFS= read -r line; do
        case "$line" in
          FAIL*) bad "${line#FAIL }" ;;
        esac
      done
      fail=1
      ;;
    *) bad "class check produced no verdict: $classes_check" ;;
  esac
else
  bad "check 11b needs dist/index.html; check 7 should have produced it"
  fail=1
fi

# ------------------------------------------ 11c. the raw-class escape hatch
note "11c. `raw` is confined to the token module, budgeted, and spelled once"
#
# **This check is a rule, and it did not start as one.**
#
# It was two Python blocks here: one matched the spelling `Tw\.raw` to ask where
# the hatch was used, the other matched the same spelling again to ask whether a
# literal was repeated. Both were claims about *text* in a language whose whole
# point is *names*, so both were defeatable by a spelling they did not enumerate:
#
#     import Tailwind as Tw exposing (Tailwind, raw)   -- `raw` now in scope
#     import Tailwind as T exposing (raw)              -- an alias for the alias
#
#     Tw.classes [ raw "max-w-2xl" ]     -- no `Tw.` to match
#     Tw.classes [ T.raw "max-w-2xl" ]   -- no spelling a regex can predict
#
# Measured on the version this replaced: a module imported `raw` unqualified and
# spelled one literal twice; the location check counted 0 uses and the repetition
# check reported `OK 0 Tw.raw literal(s)`. Nothing else noticed, because the class
# still extracts, so the stylesheet stayed byte-identical and 11b and 11d stayed
# green. The old harness covered 11c with two rows that both wrote `Tw.raw` — it
# proved the matcher worked on the form it looked for, and nothing about the form
# it did not.
#
# `Factory.NoRawLiteralEscape` asks the compiler instead. A name lookup table
# resolves `raw`, `T.raw` and `Tw.raw` to the module that defines them, so one
# pass answers both questions — the location and count, and the repetition the
# token module itself is not exempt from — for every spelling. The canary
# `src/Violations/RawEscape.elm` writes all three spellings, and the self-test
# asserts the rule fires on each; that row is the one the old text checks could
# not pass.

# **Enforcement is check 1 above, and this line says so rather than repeating it.**
#
# Check 1 runs every configured rule against `src/` and `app/` and takes its
# verdict from elm-review's JSON report, so a `NoRawLiteralEscape` finding on the
# real tree already fails this gate. Re-running the review here would be a second
# verdict on the same fact, and the previous version of this check is what a
# second verdict bought: two text matchers that agreed with each other and with
# nothing the compiler knew.
if npx --yes elm-review --config review --rules Factory.NoRawLiteralEscape 2>&1 \
     | grep -q "UNKNOWN FILTERED RULE"; then
  bad "Factory.NoRawLiteralEscape is not registered, so nothing enforces 11c"
else
  ok "enforced by Factory.NoRawLiteralEscape (check 1 is its verdict)"
fi

# ------------------------------- 11d. the stylesheet is exactly the safelist
#
# Checks 11 and 11b both pass on an over-ship, and that is not hypothetical: the
# bare `@import "tailwindcss"` this repo fixed shipped **175 KB and 2,058 rules to
# style 30 classes**, with 11b green throughout. 11 asks whether the right *file*
# exists; 11b asks whether every class the built HTML renders is defined. Neither
# can see "and two thousand rules for classes nothing can name".
#
# The invariant is set equality, not a size heuristic, because it fails in both
# directions and names which one broke:
#   * over-ship  — a rule the safelist lacks: some source is being scanned again.
#   * under-ship — a safelist class with no rule: the app names it and Tailwind
#                  refused it. 11b cannot see this; it only knows classes that
#                  reached *this* build's HTML, so a token on one route or behind
#                  a `case` the build never renders is invisible to it.
# The byte ceiling is the blunt guard, set far above today's 8,981 bytes so that
# ordinary token growth passes and a return of the over-ship cannot.
note "11d. The stylesheet is exactly the safelist, and stays within budget"
css_exact=$(python3 scripts/check-css-exact.py 2>&1)
case "$css_exact" in
  OK*)  ok "${css_exact#OK }" ;;
  FAIL*) bad "${css_exact#FAIL }" ;;
  *)    bad "stylesheet-budget check produced no verdict" ;;
esac

# ------------------------------------- 12. the add-a-page recipe is still true
note "12. The add-a-page recipe describes this tree"

# `docs/ADDING_A_PAGE.md` is the doc an agent follows first, and it makes
# checkable claims: which files to edit, which `Tokens.*` functions exist, that a
# route aliases the app's `Model`/`Msg`, and that `Seo.summary` needs an image
# record. Each is a way the doc goes stale, and a stale recipe is worse than none:
# it sends an agent confidently down a path that does not compile.
#
# It deliberately does not check the identifiers the example *invents*
# (`Reports`, `UpdatedReportNote`) — those are meant to be absent.
recipe_check=$(python3 scripts/check-recipe.py)
case "$recipe_check" in
  OK*)  ok "${recipe_check#OK }" ;;
  FAIL*) bad "${recipe_check#FAIL }" ;;
  *)    bad "recipe check produced no verdict" ;;
esac

# ------------------------- 13-15, 21-23. the docs do not lie (scripts/doc-integrity.py)
# One implementation shared with `npm run check` (ADR 0016). The checks are the
# comment ratchet (13), doc pointers (14), the glossary (15), the number of
# adversarial rows GUARANTEES.md claims (21), control-label coverage (22) and the
# harness's own `sed -i` portability (23).
# A count in a doc is a claim about another file, so it is derived from that file
# rather than trusted; a label is a claim about behaviour, so it is derived from
# the view and required in a rendered-text assertion.
note "13-15, 21-23. Comments, doc pointers, glossary, row count, labels, portability"
doc_check=$(python3 scripts/doc-integrity.py 2>&1)
doc_status=$?
while IFS= read -r line; do
  case "$line" in
    "OK 13:"*)  ok "${line#OK 13: }" ;;
    "OK 14:"*)  ok "${line#OK 14: }" ;;
    "OK 15:"*)  ok "${line#OK 15: }" ;;
    "OK 21:"*)  ok "${line#OK 21: }" ;;
    "OK 22:"*)  ok "${line#OK 22: }" ;;
    "OK 23:"*)  ok "${line#OK 23: }" ;;
    "FAIL 13:"*) bad "${line#FAIL 13: }" ;;
    "FAIL 14:"*) bad "${line#FAIL 14: }" ;;
    "FAIL 15:"*) bad "${line#FAIL 15: }" ;;
    "FAIL 21:"*) bad "${line#FAIL 21: }" ;;
    "FAIL 22:"*) bad "${line#FAIL 22: }" ;;
    "FAIL 23:"*) bad "${line#FAIL 23: }" ;;
    "") ;;
    *) bad "$line" ;;
  esac
done <<< "$doc_check"
[ "$doc_status" != "0" ] && fail=$((fail + 1))


# ------------------------------------- 16. no lint rule grows without a rule
note "16. The lint baseline has not grown"
ratchet_check=$(python3 scripts/lint-ratchet.py 2>&1)
ratchet_status=$?
case "$ratchet_check" in
  FAIL*) bad "$(printf '%s\n' "$ratchet_check" | head -1 | sed 's/^FAIL //'): $(printf '%s\n' "$ratchet_check" | tail -n +2 | tr '\n' ' ' | sed 's/^ *//;s/ *$//')" ;;
  OK*)   ok "$(printf '%s' "$ratchet_check" | tail -1 | sed 's/^OK //')" ;;
  *)     bad "the lint ratchet produced no verdict" ;;
esac
[ "$ratchet_status" != "0" ] && fail=$((fail + 1))

# ------------------------------------- 17. ADR numbers are unique and indexed
note "17. ADR numbering is unique, gapless and indexed"
adr_check=$(python3 scripts/adr-hygiene.py 2>&1)
adr_status=$?
case "$adr_check" in
  OK*)  ok "${adr_check#OK }" ;;
  FAIL*) bad "$(printf '%s\n' "$adr_check" | head -1 | sed 's/^FAIL //')" ;;
  *)    bad "the ADR check produced no verdict" ;;
esac
[ "$adr_status" != "0" ] && fail=$((fail + 1))

# ---------------------------------- 18. every lint opt-out has a stated reason
note "18. Every silenced rule has a reason"
optout_check=$(python3 scripts/lint-opt-outs.py 2>&1)
optout_status=$?
case "$optout_check" in
  OK*)  ok "${optout_check#OK }" ;;
  FAIL*) bad "$(printf '%s\n' "$optout_check" | head -1 | sed 's/^FAIL //')" ;;
  *)    bad "the lint opt-out check produced no verdict" ;;
esac
[ "$optout_status" != "0" ] && fail=$((fail + 1))

# --------------------------------------------------------------------- verdict
#
# Record the wall time so a regression is visible as a number rather than as a
# feeling (ADR 0017). This is the only stage whose time was being measured; the
# budget report named `pre-commit` and `verify` and could never judge either,
# because nothing recorded them. It stays advisory: `budget.py` always exits 0,
# because a slow gate is a defect to look at, never a build to break.
python3 scripts/budget.py record verify "$(( $(python3 -c 'import time;print(int(time.time()*1000))') - START_MS ))" >/dev/null 2>&1 || true

note "Result"
if [ "$fail" = "0" ]; then
  printf '  \033[32mAll checks passed.\033[0m\n'
else
  printf '  \033[31mVerification failed. Do not merge.\033[0m\n'
fi
exit "$fail"
