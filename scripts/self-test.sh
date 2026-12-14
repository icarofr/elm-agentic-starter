#!/usr/bin/env bash
# The gate's own adversary: a table of documented evasions, each applied to a
# throwaway copy of the repo, each asserted to make `verify.sh` fail for the
# *right* reason.
#
# WHY THIS EXISTS
#
# `README.md` used to carry a pasted transcript under "A gate that has been shown
# to fail". A pasted transcript is the exact artifact this repo exists to
# discredit: a Box 1 claim ("these evasions are caught") wearing a Box 2 costume.
# It cannot go stale loudly — the transcript keeps looking right after the check
# it describes is weakened — and nobody re-runs it.
#
# So the transcript becomes a program. `EVASIONS` below is a table of
#
#     name | mutation command | substring that must appear in the failure
#
# Each row is applied to a fresh copy of the tree. Two assertions, both required:
#
#   1. `verify.sh` exits non-zero. A gate that passes on an evasion is not a gate.
#   2. The failure output names the check we expected. Without this, *any* broken
#      tree passes — a typo in the mutation would look like a detected evasion,
#      which is the proxy failure mode in findings/01 and 02. Asserting the
#      reason is how we distinguish "the gate noticed" from "the tree was already
#      broken for an unrelated cause".
#
# The table is the documentation. Updating the gate without adding a row leaves
# the new behaviour untested; deleting a row is a visible diff in a file whose
# only job is being read.
#
# Usage:
#   bash scripts/self-test.sh              # every evasion
#   bash scripts/self-test.sh style        # rows whose name contains "style"
#
# Exit codes: 0 every evasion was caught for the right reason, 1 otherwise.

set -uo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"

note() { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32mCAUGHT\033[0m %s\n' "$*"; }
hold() { printf '  \033[32mHELD\033[0m   %s\n' "$*"; }
bad()  { printf '  \033[31mESCAPED\033[0m %s\n' "$*"; fail=1; }
broke() { printf '  \033[31mBROKEN\033[0m  %s\n' "$*"; fail=1; }

fail=0

# Usage:
#   self-test.sh                     every row
#   self-test.sh "substring"         rows whose name contains it
#   self-test.sh --shard 2/4         every fourth row, offset by one
#
# **`--shard` exists because the rows are independent and the total is the sum of
# 57 separate gate runs.** One runner executing them in series took ~28 minutes;
# the rows share nothing but the tree they read, so the work partitions cleanly.
# CI runs N shards in parallel and a final job requires all of them, which keeps
# the gate fail-closed: a shard that dies fails the whole workflow.
#
# The counter is a running index over rows that actually *run*, not over the
# table lines, so a filtered subset shards sensibly too. A row that does not
# match the current shard still returns before doing any work.
filter=""
shard_index=-1
shard_count=1

while [ $# -gt 0 ]; do
  case "$1" in
    --shard)
      shard_spec="$2"
      shard_index=$(( ${shard_spec%%/*} - 1 ))
      shard_count="${shard_spec##*/}"
      if [ "$shard_count" -lt 1 ] || [ "$shard_index" -lt 0 ] || [ "$shard_index" -ge "$shard_count" ]; then
        printf 'self-test: bad --shard %s (want N/M with 1 <= N <= M)\n' "$shard_spec" >&2
        exit 2
      fi
      shift 2
      ;;
    *)
      filter="$1"
      shift
      ;;
  esac
done

# Rows claim a slot in the order they are defined. `shard_take` is called once
# per row, before its filter check, and returns non-zero when the row belongs to
# another shard.
row_slot=0
shard_take() {
  local mine=$(( row_slot % shard_count ))
  row_slot=$(( row_slot + 1 ))
  [ "$shard_count" -eq 1 ] && return 0
  [ "$mine" -eq "$shard_index" ]
}

# A copy of the tree without build output, with the expensive directories
# symlinked so the copy is cheap and dependency resolution still works.
# `node_modules` and `elm-stuff` are caches: copying them per row would make
# this take minutes; symlinking them is honest because the *source* is what each
# mutation touches.
# `sed -i` is not portable, and the portable spelling is not obvious.
#
# BSD (macOS) takes `sed -i '' expr file`; GNU (Linux, and therefore CI) takes
# `sed -i expr file` and rejects the empty-string argument as a script. Rows
# written on a Mac looked correct locally and silently did nothing in CI: nine
# of them used BSD syntax, three escaped loudly and the rest passed for
# unrelated reasons. A mutation that no-ops is not a mutation, and a row that
# survives one proves nothing about the gate.
#
# So: never call `sed -i` in this file. Call `mutate '<expr>' <file>`, which
# writes through a temp file and behaves identically on both.
mutate() {
  local expr="$1" file="$2"
  sed "$expr" "$file" > "$file.mutate.tmp" && mv "$file.mutate.tmp" "$file"
}

# A fingerprint of every file a row could have touched.
#
# **`shasum` is macOS-only, and its absence made this check silently vacuous.**
# `shasum` lives in `/usr/bin` on macOS and is not installed on an Ubuntu runner.
# `find ... -exec shasum {} +` then produced nothing, so `before` and `after`
# were both the hash of an empty string, every mutation looked dead, and rows
# reported DEAD ROW while the gate itself was fine. It surfaced as
# "the gate went RED on code that is correct" on a `run_green` row — the one
# direction that must never fail.
#
# `sha256sum` is the GNU spelling and exists on Linux; `openssl dgst` is the
# portable third option. Pick whichever this machine has rather than assuming.
hash_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256
  else
    openssl dgst -sha256
  fi
}

hash_files() {
  if command -v sha256sum >/dev/null 2>&1; then
    xargs -0 -r sha256sum
  elif command -v shasum >/dev/null 2>&1; then
    xargs -0 -r shasum -a 256
  else
    xargs -0 -r openssl dgst -sha256
  fi
}

tree_digest() {
  local dir="$1"
  ( cd "$dir" && find . -type f \
      -not -path './node_modules/*' -not -path './elm-stuff/*' \
      -not -path './review/elm-stuff/*' -not -path './dist/*' \
      -not -path './.elm-pages/*' -not -path './gen/*' \
      -not -path './.git/*' \
      -print0 2>/dev/null \
      | LC_ALL=C sort -z \
      | hash_files 2>/dev/null ) \
    | hash_stdin | cut -d' ' -f1
}

prepare() {
  local dir="$1"
  rsync -a \
    --exclude 'node_modules' \
    --exclude 'elm-stuff' \
    --exclude '.git' \
    --exclude 'gen' \
    --exclude 'functions' \
    --exclude 'canary/review-report.json' \
    "$ROOT"/ "$dir"/
  ln -s "$ROOT/node_modules" "$dir/node_modules"
  # `elm-stuff/elm-pages/` holds generated code that `elm.json` lists as a
  # source directory, so a copy without it fails `elm-test` on a missing path
  # before any test runs. Copy it rather than symlink it: `elm-pages build`
  # writes through this directory and vite rejects an emitted chunk whose path
  # resolves back into the original tree ("must be neither absolute nor relative
  # paths, received ../../Users/..."). Both failures look like product defects
  # and make the harness blame the code for its own environment.
  if [ -d "$ROOT/elm-stuff" ]; then
    cp -R "$ROOT/elm-stuff" "$dir/elm-stuff"
  fi
  if [ -d "$ROOT/review/elm-stuff" ]; then
    mkdir -p "$dir/review"
    # **Copy, do not symlink.** It was a symlink, and it made check 4 lie.
    #
    # `elm-review` caches its *compiled config* in `review/elm-stuff`. Check 4
    # copies `review/`, deletes one rule from the copy's `ReviewConfig.elm`, and
    # asks what still fires — and when `elm-stuff` was a symlink back to the
    # original tree, the cache answered for the config the copy no longer had.
    # The rule "still fired" after being removed, so every row reported that the
    # removal did nothing.
    #
    # This was always wrong; the serial version happened to hide it, because each
    # removal rebuilt the shared cache in a different order. Parallel runs made
    # it visible on every copy. The cost is ~30MB per copy, which is not the
    # reason the harness was slow and is the reason it was wrong.
    cp -R "$ROOT/review/elm-stuff" "$dir/review/elm-stuff"
  fi
}

# name | mutation (runs with cwd = the copy) | expected guard verdict
#   a plain string means the guard must print it
#   a leading `!` means the guard must stay silent (the move is legitimate)
#
# The inverse of `run_one`. Some guarantees are "this must be allowed", and a
# harness that can only assert failure cannot see the difference between a
# guard that works and a guard that refuses everything. That distinction is
# exactly what the ratchet's adoption path needs: refusing loosening and
# refusing adoption look identical to a one-sided harness.
run_holds() {
  local name="$1" mutation="$2" expected="$3"

  shard_take || return 0
  if [ -n "$filter" ] && [[ "$name" != *"$filter"* ]]; then
    return
  fi

  local dir
  dir="$(mktemp -d)"
  prepare "$dir"

  ( cd "$dir" && eval "$mutation" ) >/dev/null 2>&1

  local out
  out="$( cd "$dir" && python3 scripts/lint-ratchet.py 2>&1 )"
  rm -rf "$dir"

  # A row asserts the *guard's* verdict. The copy has no build output, so a
  # whole-tree review reports unrelated findings (`NoUnused.Modules` and
  # friends) that have nothing to do with the mutation. What is under test is
  # whether the baseline file raise was judged as adoption or loosening, and
  # that is carried by the `raises ... over` line alone.
  local guard
  guard="$(printf '%s' "$out" | grep 'raises .* over' || true)"

  if printf '%s' "$expected" | grep -q '^!'; then
    if [ -n "$guard" ]; then
      broke "$name — the guard fired when it should have allowed adoption"
      printf '%s\n' "$guard" | sed 's/^/        /'
    else
      hold "$name"
    fi
  elif printf '%s' "$guard" | grep -q "$expected"; then
    hold "$name"
  else
    broke "$name — expected the guard to say: $expected"
    printf '%s\n' "$out" | head -4 | sed 's/^/        /'
  fi
}

# name | command (runs with cwd = the copy) | expected output substring
#
# **The inverse of `run_one`, and it exists for a verdict `run_one` cannot
# state.** `run_one` proves a mutation is caught. It cannot prove the *absence*
# of a finding, because a green gate satisfies "the expected string is absent"
# trivially. A rule that fires on working code passes every rejection row about
# the broken code it is meant to reject; the two are distinguishable only by a
# row that requires exit 0.
#
# The case that motivated this: `Factory.NoRawLiteralEscape` reports a literal
# spelled twice. A rule that counted *every* `raw` in the token module, or that
# resolved an unrelated `raw` binding to Tailwind, would have kept every
# rejection row green and broken the real tree — and no `run_one` row can say so.
run_green() {
  local name="$1" mutation="$2"

  shard_take || return 0
  if [ -n "$filter" ] && [[ "$name" != *"$filter"* ]]; then
    return
  fi

  local dir
  dir="$(mktemp -d)"
  prepare "$dir"

  ( cd "$dir" && eval "$mutation" ) >/dev/null 2>&1

  local out code
  out="$( cd "$dir" && bash scripts/verify.sh 2>&1 )"
  code=$?
  rm -rf "$dir"

  if [ "$code" != "0" ]; then
    bad "$name — the gate went RED on code that is correct"
    printf '%s\n' "$out" | grep -E "^  FAIL" | head -4 | sed 's/^/        /'
    return
  fi

  hold "$name"
}

# name | command (runs with cwd = the copy) | expected output substring
#
# A third shape, needed because not every mechanism is a guard that says yes or
# no. The budget report's job is to *report honestly*: a stage with too few
# runs must read `unjudged` rather than `PASS`, and an over-budget stage must
# still exit 0. Neither is expressible as "the gate failed", and a row that
# asserted nothing is why the budget could be claimed as harness-asserted when
# `grep budget scripts/self-test.sh` was empty.
run_shows() {
  local name="$1" command="$2" expected="$3"

  shard_take || return 0
  if [ -n "$filter" ] && [[ "$name" != *"$filter"* ]]; then
    return
  fi

  local dir
  dir="$(mktemp -d)"
  prepare "$dir"

  local out
  out="$( cd "$dir" && eval "$command" 2>&1 )"
  rm -rf "$dir"

  if printf '%s' "$out" | grep -q "$expected"; then
    hold "$name"
  else
    broke "$name — expected output matching: $expected"
    printf '%s\n' "$out" | head -6 | sed 's/^/        /'
  fi
}

# name | mutation (runs with cwd = the copy) | expected failure substring
run_one() {
  local name="$1" mutation="$2" expected="$3"

  shard_take || return 0
  if [ -n "$filter" ] && [[ "$name" != *"$filter"* ]]; then
    return
  fi

  local dir
  dir="$(mktemp -d)"
  prepare "$dir"

  # **A mutation that changes nothing must not be mistaken for one that was
  # caught.** A row here edits a literal in `src/`, `app/` or the review config.
  # When the code moves and the literal stops matching, the edit is a no-op, the
  # gate then passes or fails for reasons unrelated to the row's claim. That is
  # what happened to "silencing an application directory": it targeted
  # `ignoredDirectories = [`, the config was later reflowed, and the row reported
  # a verdict while changing no file.
  #
  # The check is a fingerprint of the mutated tree. Byte-identical means the row
  # is dead, and it fails loudly rather than earning a green it did not test.
  local before after
  before="$(tree_digest "$dir")"

  ( cd "$dir" && eval "$mutation" ) >/dev/null 2>&1
  after="$(tree_digest "$dir")"
  if [ "$before" = "$after" ]; then
    rm -rf "$dir"
    bad "$name — DEAD ROW: the mutation changed no file, so the verdict is meaningless"
    return
  fi

  local out code
  out="$( cd "$dir" && bash scripts/verify.sh 2>&1 )"
  code=$?
  rm -rf "$dir"

  # **The gate must have FAILED. A matching string is not enough.**
  #
  # `verify.sh` prints `PASS Factory.NoRawStyle fires on src/Violations/Style.elm`
  # from check 3 on every run, green or not. Rows whose expected string is a
  # rule name were therefore satisfied by a *passing* gate — which is why a
  # no-op mutation (the BSD `sed -i ""` portability bug) reported CAUGHT while
  # `verify` exited 0 having caught nothing. The exit code is the only honest
  # signal that the mutation was detected at all; the string only says *which*
  # check noticed.
  if [ "$code" = "0" ]; then
    bad "$name — the gate stayed GREEN: the mutation was not detected at all"
    printf '%s\n' "$out" | grep -E "^  PASS" | head -3 | sed 's/^/        /'
    return
  fi

  if ! printf '%s' "$out" | grep -q "$expected"; then
    # **Distinguish "the rule missed it" from "the gate never got to judge".**
    #
    # This is not hypothetical. Before check 0 existed, a copy had no
    # `.elm-pages/`, so `elm-review` could not resolve `app/` and errored out
    # with `NoUnused.*` and `MessageNaming` noise. This row then printed
    # "ESCAPED nested child message", which blames the rule for a harness that
    # never ran the rule. An escape claim that is really an environment failure
    # is worse than a red row: it invites someone to weaken a check that is fine.
    if printf '%s' "$out" | grep -qE "did not produce \.elm-pages/Main\.elm|did not produce \.elm-tailwind/Tailwind\.elm|the canary project has no \.elm-tailwind|could not parse application review report"; then
      bad "$name — INCONCLUSIVE: the gate could not run (see check 0)"
    else
      bad "$name — expected failure matching: $expected"
    fi
    printf '%s\n' "$out" | grep -E 'FAIL' | head -4 | sed 's/^/        /'
    return
  fi

  ok "$name"
}

# name | mutation (runs with cwd = the copy) | the check expected to catch it
#
# **The inverse of `run_one`, and the point of the whole harness.**
#
# Every other row asks "does the gate reject a known-bad input?" That is a
# statement about the *checks*. This one asks the question the product matters
# for: "if the code stops doing what its label says, does the gate notice?"
#
# It exists because the meta-layer could not see the defect class it was
# looking for. Two controls shipped with labels that disagreed with their
# handlers — one called `Requests.loadOrders` from a button marked "Checkout",
# one did nothing at all — and every check was green, because
# `Factory.NoDeadMessage` only requires a constructor to be *produced*. A
# message can be produced by a button and still do the wrong thing.
#
# **The third argument is what makes this row honest.** A copy has no
# `.elm-pages/`, so `elm-pages build` fails there for environmental reasons and
# the gate exits non-zero whatever the mutation was. Asserting only "the gate
# went red" therefore passes for every row, including ones the product would
# ship. The row must name the check that caught it.
run_user_break() {
  local name="$1" mutation="$2" expected="$3"

  shard_take || return 0
  if [ -n "$filter" ] && [[ "$name" != *"$filter"* ]]; then
    return
  fi

  local dir
  dir="$(mktemp -d)"
  prepare "$dir"

  local before after
  before="$(tree_digest "$dir")"

  ( cd "$dir" && eval "$mutation" ) >/dev/null 2>&1
  after="$(tree_digest "$dir")"
  if [ "$before" = "$after" ]; then
    rm -rf "$dir"
    bad "$name — DEAD ROW: the mutation changed no file, so the verdict is meaningless"
    return
  fi

  local out code
  out="$( cd "$dir" && bash scripts/verify.sh 2>&1 )"
  code=$?
  rm -rf "$dir"

  if [ "$code" = "0" ]; then
    bad "$name — the gate stayed GREEN on a user-visible break"
    return
  fi

  # A red gate is not enough: name the check, so a copy-only build failure
  # cannot stand in for a test that actually caught the behaviour.
  if printf '%s' "$out" | grep -q "elm-pages build failed\|dist/api-patterns.json missing"; then
    bad "$name — INCONCLUSIVE: the copy failed to build; no test judged the mutation"
    return
  fi

  if printf '%s' "$out" | grep -q "$expected"; then
    ok "$name"
  else
    bad "$name — the gate failed, but not for $expected"
    printf '%s\n' "$out" | grep -E "FAIL" | head -3 | sed 's/^/        /'
  fi
}

# ---------------------------------------------------------------------------
# The table.
#
# Each mutation writes a violation into the *product*, not into `canary/`:
# canaries are already known to fail, so mutating them proves nothing about
# whether the rules hold on `src/`.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# The other direction: a user-visible break must turn the gate red.
#
# These rows are the exit criterion installed as a standing check. They ask
# whether a *behavioural* defect, not a rule violation, is caught — which is
# the one class of defect the rest of this harness structurally cannot see.
# ---------------------------------------------------------------------------
note "A user-visible break turns the gate red"

run_user_break \
  "a price loses its sign" \
  'python3 - <<'"'"'EOF'"'"'
p = "src/Domain/Money.elm"
s = open(p).read()
s = s.replace("if value < 0 then", "if False then", 1)
open(p, "w").write(s)
EOF' \
  "elm-test failed: formats a negative amount with a leading sign"

run_user_break \
  "a control labelled Buy again does nothing" \
  'python3 - <<'"'"'EOF'"'"'
p = "src/Page/OrderDetail.elm"
s = open(p).read()
s = s.replace("            ( withDetail model (buyAgain model.orderDetail.quantity), Cmd.none )",
              "            ( model, Cmd.none )")
open(p, "w").write(s)
EOF' \
  "elm-test failed: buying after typing a quantity records the order and says so"

note "Documented evasions, each asserted to be caught"

run_one \
  "framework code generation blocked" \
  'rm -rf .elm-pages && printf "not a directory\n" > .elm-pages' \
  "did not produce .elm-pages/Main.elm"

run_one \
  "raw style in a page" \
  'printf "\n\nsideEffect : Html.Html msg\nsideEffect =\n    Html.div [ Html.Attributes.style \"margin\" \"13px\" ] []\n" >> src/Page/Home.elm
   mutate "s|^import Design.Tokens as Tokens|import Design.Tokens as Tokens\nimport Html\nimport Html.Attributes|" src/Page/Home.elm' \
  "Factory.NoRawStyle"

run_one \
  "generic attribute constructor" \
  'cat > src/Leak.elm <<'"'"'EOF'"'"'
module Leak exposing (leak)

import Html
import Html.Attributes as Attr


leak : Html.Html msg
leak =
    Html.div [ Attr.attribute "style" "margin: 13px" ] []
EOF' \
  "Factory.NoRawStyle"

run_one \
  "a raw style laundered through a helper binding" \
  'cat > src/Leak.elm <<'"'"'EOF'"'"'
module Leak exposing (leak)

import Html exposing (Html)
import Html.Attributes as Attr


laundered : Html.Attribute msg
laundered =
    Attr.style "margin" "13px"


leak : Html msg
leak =
    Html.div [ laundered ] [ Html.text "x" ]
EOF' \
  "Factory.NoRawStyle"

run_one \
  "hand-written stylesheet" \
  'echo "body { color: red }" > leaked.css' \
  "hand-written stylesheet"

run_one \
  "nested child message" \
  'cat > src/Child.elm <<'"'"'EOF'"'"'
module Child exposing (Action(..))


type Action
    = ClickedChild
EOF
   cat > src/Nest.elm <<'"'"'EOF'"'"'
module Nest exposing (Msg(..))

import Child


type Msg
    = GotChild Child.Action
EOF' \
  "Factory.NoChildMessage"

run_one \
  "route-local state machine" \
  'cat > app/Route/Leak.elm <<'"'"'EOF'"'"'
module Route.Leak exposing (ActionData, Data, Model, Msg, RouteParams, route)

import BackendTask exposing (BackendTask)
import FatalError exposing (FatalError)
import Head
import RouteBuilder exposing (StatefulRoute, App)


type alias RouteParams =
    {}


type alias Data =
    {}


type alias ActionData =
    {}


type Model
    = Model String


type Msg
    = Clicked


route : StatefulRoute RouteParams Data ActionData Model Msg
route =
    RouteBuilder.single { head = \_ -> [], data = BackendTask.succeed Data }
        |> RouteBuilder.buildWithLocalState
            { view = \_ _ _ -> { title = "x", body = [] }
            , update = \_ _ _ m -> ( m, Cmd.none )
            , init = \_ _ -> ( Model "", Cmd.none )
            , subscriptions = \_ _ _ _ -> Sub.none
            }
EOF' \
  "Factory.NoRouteState"

run_one \
  "unexposed domain constructor becomes exposed" \
  'mutate "s|^module Domain.Email exposing|module Domain.Email exposing (Email(..)) exposing|" src/Domain/Email.elm
   mutate "s|^module Domain.Email exposing (Email(..)) exposing.*|module Domain.Email exposing (Email(..), EmailError(..), fromString, toString)|" src/Domain/Email.elm' \
  "Factory.OpaqueDomain"

run_one \
  "raw asset path" \
  'cat > src/Leak.elm <<'"'"'EOF'"'"'
module Leak exposing (leak)

import Html
import Html.Attributes as Attr


leak : Html.Html msg
leak =
    Html.img [ Attr.src "/images/icon-png.png" ] []
EOF' \
  "Factory.NoRawAssetPath"

run_one \
  "deleted rule from the registry" \
  'python3 - <<'"'"'EOF'"'"'
import json
p = "review/rule-registry.json"
d = json.load(open(p))
d["rules"] = [r for r in d["rules"] if r["id"] != "Factory.NoDeadMessage"]
open(p, "w").write(json.dumps(d, indent=2) + "\n")
EOF' \
  "registry\|NoDeadMessage"

run_one \
  "rule removed from ReviewConfig" \
  'mutate "/, Factory.NoDeadMessage.rule/d" review/src/ReviewConfig.elm' \
  "NoDeadMessage\|removing"

run_one \
  "canary deleted" \
  'rm -f canary/src/Violations/Dead.elm' \
  "Factory.NoDeadMessage names canary\|does not exist"

run_one \
  "silencing an application directory" \
  'mutate "s|    \[ \"src/Api\"|    [ \"src/Page\"|" review/src/ReviewConfig.elm' \
  "inside source directory\|silenc"

run_one \
  "declared API route with no body" \
  'python3 - <<'"'"'EOF'"'"'
p = "app/Api.elm"
s = open(p).read()
s = s.replace(
    "ApiRoute.succeed",
    "ApiRoute.preRender (\\\\_ -> BackendTask.succeed []) |> ApiRoute.literal \"api\" |> ApiRoute.slash |> ApiRoute.literal \"ghost\" |> ApiRoute.preRender (\\\\_ -> BackendTask.succeed []) |> ApiRoute.single",
    1,
)
open(p, "w").write(s)
EOF' \
  "API route\|produced a real"

run_one \
  "stale add-a-page recipe" \
  'python3 - <<'"'"'EOF'"'"'
import re
p = "src/Design/Tokens.elm"
s = open(p).read()
# Remove the `textInput` export and its definition, whichever line layout
# elm-format chose. Anchoring on ", textInput)" was format-dependent: elm-format
# rewrote the exposing list onto one long line and the mutation silently matched
# nothing, which the harness reported as a DEAD ROW — the correct verdict.
s = re.sub(r",\s*textInput\b", "", s, count=1)
open(p, "w").write(s)
EOF' \
  "Tokens.textInput"

run_one \
  "a doc link to a heading that was renamed" \
  'printf "\nSee [nowhere](#this-heading-does-not-exist).\n" >> docs/GATE.md' \
  "is not a heading in that page"

run_one \
  "a doc citing an ADR number that was never written" \
  'printf "\nSee ADR 0099 for the reasoning.\n" >> docs/GATE.md' \
  "cites ADR 0099, which does not exist"

run_one \
  "a harness row written with the non-portable sed spelling" \
  'printf "%s\n" "run_one x sed -i \"\" \"s|a|b|\" src/x.elm y" >> scripts/self-test.sh' \
  "calls \`sed -i\`, which no-ops on Linux"

run_one \
  "comment reintroduced in a clean file" \
  'printf "\n-- a new comment\n" >> src/Page/Home.elm' \
  "Factory.NoComment"

run_one \
  "allowlist entry with no comment behind it" \
  'python3 - <<'"'"'EOF'"'"'
p = "review/src/Factory/NoComment.elm"
s = open(p).read()
s = s.replace("allowlist =\n    []", "allowlist =\n    [ \"src/Catalog.elm\" ]", 1)
open(p, "w").write(s)
EOF' \
  "no comments left"

run_one \
  "glossary forgetting a domain type" \
  'python3 - <<'"'"'EOF'"'"'
body = open("GLOSSARY.md").read()
kept = [
    line for line in body.split("\n")
    if not line.startswith("| **Money**")
]
open("GLOSSARY.md", "w").write("\n".join(kept))
EOF' \
  "GLOSSARY.md does not name"

run_one \
  "glossary type with its approval citation stripped" \
  'python3 - <<'"'"'EOF'"'"'
import re
body = open("GLOSSARY.md").read()
body = re.sub(r" Approved: [^|]*\|", " |", body)
open("GLOSSARY.md", "w").write(body)
EOF' \
  "without an Approved: citation"

run_one \
  "a duplicate ADR number" \
  'python3 - <<'"'"'EOF'"'"'
import os, re

names = sorted(
    name for name in os.listdir("docs/adr")
    if re.match(r"^\d{4}-", name)
)
first = names[0]
number = first.split("-", 1)[0]
open(f"docs/adr/{number}-second-claim.md", "w").write(
    open(f"docs/adr/{first}").read()
)
EOF' \
  "both claim"

run_one \
  "an ADR number skipped" \
  'python3 - <<'"'"'EOF'"'"'
import os, re

names = sorted(
    name for name in os.listdir("docs/adr")
    if re.match(r"^\d{4}-", name)
)
highest = names[-1]
number, rest = highest.split("-", 1)
new_number = f"{int(number) + 1:04d}"
new_name = f"{new_number}-{rest}"

os.rename(f"docs/adr/{highest}", f"docs/adr/{new_name}")
body = open("docs/adr/README.md").read()
body = body.replace(f"({highest})", f"({new_name})")
open("docs/adr/README.md", "w").write(body)
EOF' \
  "is missing"

run_one \
  "a lint violation grown past the baseline" \
  'printf "\n\nunusedValue : Int\nunusedValue =\n    1\n" >> src/Page/Home.elm' \
  "lint baseline grew"

run_one \
  "a silenced directory with no stated reason" \
  'python3 - <<'"'"'EOF'"'"'
p = "review/src/ReviewConfig.elm"
s = open(p).read()
s = s.replace("    [ \"src/Api\"", "    [ \"src/Sneaky\"\n    , \"src/Api\"", 1)
open(p, "w").write(s)
EOF' \
  "has no row explaining why"

run_one \
  "the baseline file itself raised to swallow a violation" \
  'git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm base
   python3 - <<'"'"'EOF'"'"'
import json
path = "review/lint-baseline.json"
d = json.load(open(path))
d["src/Page/Home.elm NoUnused.Variables"] = 5
json.dump(d, open(path, "w"), indent=2)
EOF' \
  "raises src/Page/Home.elm"

run_holds \
  "adopting a rule records its findings without tripping the guard" \
  'git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm base
   python3 - <<'"'"'EOF'"'"'
import json
json.dump({"src/Page/Home.elm NoMissingTypeAnnotationInLetIn": 2},
          open("review/lint-baseline.json", "w"), indent=2)
EOF' \
  "!adoption"

run_holds \
  "raising a count for a rule that is already on is refused" \
  'git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm base
   python3 - <<'"'"'EOF'"'"'
import json
json.dump({"src/Page/Home.elm NoUnused.Variables": 2},
          open("review/lint-baseline.json", "w"), indent=2)
EOF' \
  "raises src/Page/Home.elm"

run_shows \
  "a stage with too few runs is reported unjudged, not as passing" \
  'git init -q .
   for i in 1 2 3; do python3 scripts/budget.py record verify 1000 >/dev/null; done
   python3 scripts/budget.py 2>&1 || true' \
  "verify        3 run(s)   unjudged"

run_shows \
  "an over-budget stage is named and the report still exits 0" \
  'git init -q .
   d=$(git rev-parse --git-common-dir)
   : > "$d/verify-times.log"
   for i in $(seq 30); do python3 scripts/budget.py record verify 60000 >/dev/null; done
   out=$(python3 scripts/budget.py); code=$?
   if printf "%s" "$out" | grep -q "RESULT: FAIL (verify over budget)" && [ "$code" = "0" ]; then
     echo "NAMED-OVER-AND-EXITED-ZERO"
   else
     echo "named=$(printf "%s" "$out" | grep -c "over budget") exit=$code"
   fi' \
  "NAMED-OVER-AND-EXITED-ZERO"

run_one \
  "a past ADR edited instead of appended to" \
  'git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm base
   mutate "s|^## Decision|## Decided|" docs/adr/0001-one-flat-model.md' \
  "edits an existing ADR"

run_one \
  "a stated reason whose exemption was removed" \
  'mutate "s|    , \"gen\"||" review/src/ReviewConfig.elm' \
  "does not ignore it"

run_user_break \
  "state left stale across a successful save" \
  'mutate "s|email = Just email, draft = \"\", error = Nothing|email = Just email, draft = \"\"|" src/Page/Account.elm' \
  "elm-test failed: a failed save, a successful save and a sign-out leave no error on screen"

run_one \
  "a control relabelled to promise something it does not do" \
  'mutate "s|Save\"|Delete account\"|" src/Page/Account.elm' \
  "a control's label is not asserted"

run_one \
  "a doc row count that drifts from the harness" \
  'python3 - <<'"'"'EOF'"'"'
import re
p = "docs/GUARANTEES.md"
s = open(p).read()
m = re.search(r"(\d+) rows", s)
s = s.replace(f"{m.group(1)} rows", f"{int(m.group(1)) - 1} rows", 1)
open(p, "w").write(s)
EOF' \
  "GUARANTEES.md claims"

run_one \
  "the shell is given a message it could send" \
  'python3 - <<'"'"'EOF'"'"'
p = "app/Shared.elm"
s = open(p).read()
s = s.replace("type alias Msg =\n    Never", "type alias Msg =\n    ()", 1)
open(p, "w").write(s)
EOF' \
  "elm-test did not compile: the type-level guard fired"

# **The Tailwind rows. Each is a way a class can be silently unstyled, and each
# must be caught by the check that names it.** These exist because the extractor
# contract is a property of a package, not of this repo's intent: every mutation
# below compiles, renders a class into the DOM, and produces no CSS rule unless a
# check says otherwise.

run_one \
  "a class list computed with List.map" \
  'mutate "s|\[ classes \[ Tw.min_h_screen, Tw.bg_simple Theme.canvas, Tw.text_simple Theme.ink \] \]|[ classes (List.map identity [ Tw.min_h_screen ]) ]|" src/Design/Tokens.elm' \
  "Factory.ClassesAreLiteral"

run_one \
  "a class list built by appending two lists" \
  'mutate "s|        \[ classes$|        [ classes ([] ++ [])$|" src/Design/Tokens.elm' \
  "Factory.ClassesAreLiteral"

run_one \
  "a literal class that names no utility, so Tailwind emits no rule" \
  'mutate "s|classes \[ Tw.min_h_screen, Tw.bg_simple Theme.canvas, Tw.text_simple Theme.ink \]|classes [ Tw.min_h_screen, Tw.bg_simple Theme.canvas, Tw.text_simple Theme.ink, Tw.raw \"bg-nonexistent\" ]|" src/Design/Tokens.elm' \
  "has no \`.bg-nonexistent\` rule"

run_one \
  "a raw class outside the sanctioned token module" \
  'mutate "s|Tw.text_3xl|Tw.raw \"text-4xl\"|" src/Design/Tokens.elm
   mutate "s|^import Html exposing (Html)|import Html exposing (Html)\nimport Tailwind as Tw|" src/Page/Home.elm
   mutate "s|                    Tokens.p \"Loading…\"|                    Html.div [ Tw.classes [ Tw.raw \"flex\" ] ] [ Tokens.p \"Loading…\" ]|" src/Page/Home.elm' \
  "is the escape hatch, and it belongs in \`Design.Tokens\`"

run_one \
  "the stylesheet scan re-enabled, so the generated catalog ships" \
  'mutate "s|@import \"tailwindcss\" source(none);|@import \"tailwindcss\";|" app/style.css' \
  "unrendered classes exceed"

run_one \
  "a second hand-written stylesheet" \
  'printf "body { color: red; }\n" > app/extra.css' \
  "hand-written stylesheet app/extra.css"

# The 11d pair. Both directions are rows because they fail for different reasons,
# and a check that only proves one direction is half a check: an over-ship passes
# "every rendered class is defined" and an under-ship passes "every rule is in the
# safelist". The over-ship row reuses the bare-import mutation above but asserts a
# *different* verdict, which is the point — two checks catch the same cause by
# asking different questions.
run_one \
  "the safelist names a class Tailwind refuses, so a token styles nothing" \
  'mutate "s|Tw.min_h_screen, Tw.bg_simple Theme.canvas|Tw.min_h_screen, Tw.bg_simple Theme.canvas, Tw.raw \"not-a-utility\"|" src/Design/Tokens.elm' \
  "safelist class(es) produced no rule"

# The repetition half of 11c. This mutation is deliberately inside the *one*
# file the location half allows `raw` in: a location-keyed exemption is exactly
# what hid six copies of a literal in the project this was ported from, so the
# row proves the exemption does not exist for repetition.
run_one \
  "a raw literal spelled twice inside the token module" \
  'mutate "s|\\[ Tw.raw \"max-w-shell\"|\\[ Tw.raw \"max-w-shell\"\\n            , Tw.raw \"max-w-shell\"|" src/Design/Tokens.elm' \
  "is spelled 2 times"

# The three evasions the regex versions of 11c could not see, one row each. They
# are separate rows because they fail through different mechanisms and a fix for
# one is not a fix for the others: `exposing (raw)` puts the name in scope,
# `as T` changes the qualifier, and a local binding shadows the name entirely.
# Measured on the version this replaced: each of the first two reported
# `OK 0 raw literal(s)` while the page carried a raw class.
run_one \
  "the raw hatch reached through an unqualified import" \
  'mutate "s|import Html exposing (Html)|import Html exposing (Html)\nimport Tailwind exposing (Tailwind, raw)|" src/Page/Home.elm
   mutate "s|        \\[ Tokens.h1 \"Orders\"|        [ Tokens.h1 \"Orders\"\n        , Tokens.p (raw \"smuggled\")|" src/Page/Home.elm' \
  "is the escape hatch, and it belongs in \`Design.Tokens\`"

run_one \
  "the raw hatch reached through a second module alias" \
  'mutate "s|import Html exposing (Html)|import Html exposing (Html)\nimport Tailwind as T exposing (raw)|" src/Page/Home.elm
   mutate "s|        \\[ Tokens.h1 \"Orders\"|        [ Tokens.h1 \"Orders\"\n        , Tokens.p (T.raw \"smuggled\")|" src/Page/Home.elm' \
  "is the escape hatch, and it belongs in \`Design.Tokens\`"

# **The other direction, and it is not a formality.** A rule that fires on
# correct code passes every rejection row below it, because `run_one` only asks
# whether a broken tree was caught. These three are correct trees that a
# plausible implementation would reject: one that counted every `raw` token as a
# repetition, one off by one on the budget, and one that matched the *word* `raw`
# wherever it appeared instead of the function it resolves to.
run_green \
  "the tree as shipped is green" \
  'true'

run_green \
  "a second, distinct raw literal inside the budget stays green" \
  'mutate "s|\\[ Tw.raw \"max-w-shell\"|\\[ Tw.raw \"max-w-shell\"\n            , Tw.raw \"max-w-prose\"|" src/Design/Tokens.elm'

run_green \
  "an identifier that merely spells raw is not a use of the hatch" \
  'mutate "s|^import Shared.RemoteData as RemoteData|import Shared.RemoteData as RemoteData\n\n\nrawWidth : String\nrawWidth =\n    \"w-full\"|" src/Page/Home.elm
   mutate "s|                    Tokens.p \"Loading…\"|                    Tokens.p (rawWidth ++ \"Loading…\")|" src/Page/Home.elm'

run_one \
  "the stylesheet loaded from a link instead of the bundle" \
  'mutate "s|</script>|</script>\n<link rel=\"stylesheet\" href=\"/app/style.css\" />|" elm-pages.config.mjs' \
  "injects a stylesheet <link>"

note "Result"
if [ "$fail" = "0" ]; then
  printf '  \033[32mEvery documented evasion was caught by the gate, for the stated reason.\033[0m\n'
else
  printf '  \033[31mAt least one evasion escaped. The gate is weaker than the docs claim.\033[0m\n'
fi
exit "$fail"
