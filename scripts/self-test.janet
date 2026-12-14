#!/usr/bin/env janet
# The gate's own adversary: a table of documented evasions, each applied to a
# throwaway copy of the repo, each asserted to make `verify.janet` fail for the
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
# So the transcript becomes a program. `rows` below is a table of
#
#     kind | name | mutation | the verdict that must appear
#
# Each row is applied to a fresh copy of the tree. Two assertions, both required:
#
#   1. `verify.janet` exits non-zero. A gate that passes on an evasion is not a gate.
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
#   janet scripts/self-test.janet              # every evasion
#   janet scripts/self-test.janet style        # rows whose name contains "style"
#   janet scripts/self-test.janet --shard 2/4  # every fourth row, offset by one
#
# **`--shard` exists because the rows are independent and the total is the sum of
# 53 separate gate runs.** One runner executing them in series took ~28 minutes;
# the rows share nothing but the tree they read, so the work partitions cleanly.
# CI runs N shards in parallel and a final job requires all of them, which keeps
# the gate fail-closed: a shard that dies fails the whole workflow.
#
# The counter is a running index over rows that actually *run*, not over the
# table entries, so a filtered subset shards sensibly too. A row that does not
# match the current shard still returns before doing any work.
#
# Exit codes: 0 every evasion was caught for the right reason, 1 otherwise,
# 2 a malformed `--shard` argument.

(import ./janet/lib/support :prefix "s/")

# ---- output ---------------------------------------------------------------

(var failures 0)
(var slot 0)

(defn note [text]
  (print "")
  (print (string "\e[1m" text "\e[0m")))

(defn caught [text] (print (string "  \e[32mCAUGHT\e[0m   " text)))
(defn held [text]   (print (string "  \e[32mHELD\e[0m     " text)))
(defn escaped [text] (do (print (string "  \e[31mESCAPED\e[0m  " text)) (set failures 1)))
(defn broke [text]  (do (print (string "  \e[31mBROKEN\e[0m   " text)) (set failures 1)))

(defn indent-lines
  "`text` with eight spaces before each of its first `n` lines, for a failure
  message that shows what the gate actually said."
  [text n]
  (var shown 0)
  (each line (string/split "\n" text)
    (when (and (< shown n) (> (length (string/trim line)) 0))
      (print (string "        " line))
      (++ shown))))

# ---- process helpers ------------------------------------------------------

(defn run
  "Run `argv` in directory `dir`; return [exit-code combined-output].

  Janet's `os/spawn` has no cwd option, so the directory is part of the command.
  stderr is folded into stdout, matching the shell harness's `2>&1`: a mutation
  that fails writes to stderr and the row's expectation may match either."
  [dir argv]
  (def handle (os/spawn ["sh" "-c"
                         (string "cd \"" dir "\" && exec "
                                 (string/join (map |(string "'" (string/replace-all "'" "'\\''" $) "'") argv) " ")
                                 " 2>&1")]
                        :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (def err (:read (get handle :err) :all))
  (def code (:wait handle))
  [code (string (or out "") (or err ""))])

(defn has?
  "Whether `pattern` occurs in `text`, as a **regular expression**.

  The expectations are written as alternations — `registry|NoDeadMessage`,
  `inside source directory|silenc` — because the shell harness matched them with
  `grep`. Comparing them as literals made every such row report ESCAPED on a gate
  that had failed for exactly the stated reason. `string/find` cannot do this:
  `find` iterates a collection, and a string iterates its bytes, so it answers an
  index question, not a substring one."
  [pattern text]
  (def text (or text ""))
  # `|` separates alternatives. A PEG alternation is not reachable here: peg
  # patterns are anchored at the start index, `|` inside a *string* pattern is a
  # literal, and an outer `(| ...)` is parsed as a rule call. Splitting on the
  # separator and testing each alternative as a literal substring is what `grep`
  # did for these rows.
  (var found false)
  (each alternative (string/split "|" pattern)
    (when (string/find alternative text) (set found true)))
  found)

(defn sh
  "Run a shell fragment in `dir`; return [exit-code combined-output].

  The rows are shell fragments — heredocs, pipelines, a temporary `git` — and
  rewriting each one as an argv vector would change what is under test. What is
  under test is the *gate*, so the mutation stays in the language it was written
  in and runs through `sh`, exactly as the shell version ran it through `eval`."
  [dir script]
  # `os/spawn` has no `:cd`; the directory change is part of the command.
  (def handle (os/spawn ["sh" "-c"
                         (string "cd \"" dir "\" && PATH=\"" dir "/.self-test-bin:$PATH\" "
                                 "exec sh -c "
                                 (string "'" (string/replace-all "'" "'\\''" script) "'"))]
                        :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (def err (:read (get handle :err) :all))
  (def code (:wait handle))
  [code (string (or out "") (or err ""))])

# ---- the tree fingerprint -------------------------------------------------
#
# **A mutation that changes nothing must not be mistaken for one that was
# caught.** A row edits a literal in `src/`, `app/` or the review config. When the
# code moves and the literal stops matching, the edit is a no-op, the gate then
# passes or fails for reasons unrelated to the row's claim. That is what happened
# to "silencing an application directory": it targeted `ignoredDirectories = [`,
# the config was later reflowed, and the row reported a verdict while changing no
# file.
#
# `os/stat` gives size and modification time; that is enough to answer "did these
# bytes change" for a tree this harness has just copied, and it needs no external
# hashing tool. The shell version shelled out to `shasum`, which does not exist on
# a Linux runner — both sides were then the hash of an empty string, so every
# mutation "changed nothing" and rows reported DEAD ROW on a healthy gate.
(def skip-prefixes
  @["./node_modules/" "./elm-stuff/" "./review/elm-stuff/" "./dist/"
    "./.elm-pages/" "./gen/" "./.git/" "./.elm-tailwind/" "./canary/elm-stuff/"])

(defn tree-digest [dir]
  (def parts @[])
  (defn visit [current relative]
    (each entry (os/dir current)
      (def child-rel (if (empty? relative) entry (string relative "/" entry)))
      (def child (string current "/" entry))
      (def skip? (not (nil? (find |(string/has-prefix? $ (string "./" child-rel)) skip-prefixes))))
      (unless skip?
        (def mode (os/stat child :mode))
        (cond
          (= mode :directory)
            (visit child child-rel)

          (= mode :file)
            (do
              (def info (os/stat child))
              (array/push parts (string child-rel ":" (get info :size) ":" (get info :modified))))))))
  (visit dir "")
  (string (hash (string/join (sort parts) "\n"))))

(defn settle
  "Wait until the filesystem's modification clock has moved past `stamp`.

  **`os/stat`'s `:modified` has one-second resolution on this platform.** A row
  copies the tree and mutates it within the same second, so the edited file's
  size and timestamp are indistinguishable from the original and the digest says
  nothing changed — a DEAD ROW verdict on a mutation that definitely ran. The
  shell version hashed bytes and could not see this. Sleeping to the next second
  is what makes a byte-level answer possible without shelling out to `sha256sum`,
  which does not exist on a Linux runner."
  [stamp]
  (var waited 0)
  (while (<= (os/time) stamp)
    (os/sleep 0.05)
    (++ waited)
    (when (> waited 400) (break))))

# ---- a copy of the tree ------------------------------------------------
#
# Without build output, with the expensive directories symlinked so the copy is
# cheap and dependency resolution still works. `node_modules` is a cache: copying
# it per row would take minutes, and symlinking it is honest because the *source*
# is what each mutation touches.
#
# `elm-stuff/elm-pages/` holds generated code that `elm.json` lists as a source
# directory, so a copy without it fails `elm-test` on a missing path before any
# test runs. It is copied rather than symlinked: `elm-pages build` writes through
# this directory and vite rejects an emitted chunk whose path resolves back into
# the original tree. Both failures look like product defects and make the harness
# blame the code for its own environment.
#
# `review/elm-stuff` is also copied, not symlinked: `elm-review` caches its
# *compiled config* there, check 4 deletes one rule from the copy's
# `ReviewConfig.elm`, and a symlink lets the cache answer for a config the copy no
# longer has. Every removal then reported that it did nothing.
(defn prepare [root dir]
  (run (s/abs "") ["rsync" "-a"
                   "--exclude" "node_modules"
                   "--exclude" "elm-stuff"
                   "--exclude" ".git"
                   "--exclude" "gen"
                   "--exclude" "functions"
                   "--exclude" "canary/review-report.json"
                   "--exclude" "dist"
                   (string root "/") (string dir "/")])
  # `.elm-pages/` and `.elm-tailwind/` are listed as `source-directories` in
  # `elm.json`. Excluding them made every `elm-test` in a copy fail with "It
  # doesn't exist though" *before* running a test, so the type-guard row blamed a
  # missing directory instead of the mutation. The shell harness never excluded
  # them; the port added the exclude to save space and broke the contract.
  (each generated [".elm-pages" ".elm-tailwind"]
    (when (os/stat (string root "/" generated))
      (run (s/abs "") ["cp" "-R" (string root "/" generated) (string dir "/" generated)])))
  (run dir ["ln" "-s" (string root "/node_modules") (string dir "/node_modules")])
  (when (s/exists? (string root "/elm-stuff"))
    (run (s/abs "") ["cp" "-R" (string root "/elm-stuff") (string dir "/elm-stuff")]))
  (when (s/exists? (string root "/review/elm-stuff"))
    (run (s/abs "") ["cp" "-R" (string root "/review/elm-stuff") (string dir "/review/elm-stuff")]))
  # **The rows call `mutate`, so the copy must define it.** In the shell harness
  # every row ran inside the script that defined the helper. Here each mutation
  # runs in a fresh shell in a copy of the tree, where that function does not
  # exist — so `mutate "s|a|b|" file` exited 127 and *every* row that used it
  # reported DEAD ROW. Installing it into the copy is what makes the table
  # portable rather than dependent on the harness's own shell.
  (def bin (string dir "/.self-test-bin"))
  (os/mkdir bin)
  (with [handle (file/open (string bin "/mutate") :w)]
    (file/write handle
      (string "#!/bin/sh\n"
              "# `sed -i` is not portable: BSD takes `sed -i '' expr file`, GNU\n"
              "# takes `sed -i expr file` and rejects the empty-string argument as a\n"
              "# script. Writing through a temp file behaves identically on both.\n"
              "expr=$1; file=$2\n"
              "sed \"$expr\" \"$file\" > \"$file.mutate.tmp\" && mv \"$file.mutate.tmp\" \"$file\"\n")))
  (run (s/abs "") ["chmod" "+x" (string bin "/mutate")]))

(defn temp-dir []
  (def out (run (s/abs "") ["mktemp" "-d"]))
  (string/trim (get out 1)))

(defn rm-rf [dir]
  (when (os/stat dir) (run (s/abs "") ["rm" "-rf" dir])))

# ===========================================================================
# The five verdicts a row can assert.
# ===========================================================================
#
# `hold` — the guard must allow a legitimate change. It is the inverse of `one`,
# and a harness that can only assert failure cannot tell a working guard from one
# that refuses everything. That distinction is what the ratchet's adoption path
# needs: refusing loosening and refusing adoption look identical to a one-sided
# harness.
#
# `green` — the tree is *correct* and the gate must stay green. This exists for a
# verdict `one` cannot state: `one` proves a mutation is caught, and it cannot
# prove the *absence* of a finding, because a green gate satisfies "the expected
# string is absent" trivially. A rule that fires on working code passes every
# rejection row about the broken code it is meant to reject; the two are
# distinguishable only by a row that requires exit 0.
#
# `shows` — the command must *print* an invariant. Not every mechanism is a guard
# that says yes or no: the budget report's job is to report honestly, so a stage
# with too few runs must read `unjudged` rather than `PASS`, and an over-budget
# stage must still exit 0. Neither is expressible as "the gate failed".
#
# `user-break` — a *behavioural* defect, not a rule violation, must turn the gate
# red. This is the one class of defect the rest of this harness structurally
# cannot see: it exists because two controls shipped with labels that disagreed
# with their handlers and every rule was green.

(defn- run-gate
  "The gate's own verdict for the copy in `dir`."
  [dir]
  (def [code out] (run dir ["janet" "scripts/verify.janet"]))
  [code out])

(defn- dead-row? [dir before]
  (= before (tree-digest dir)))

(defn- mutate-and-digest
  "Apply `mutation` in `dir`; return the digest afterwards."
  [dir mutation]
  # The `:modified` stamp has one-second resolution, so a mutation applied in the
  # same second as the copy is invisible to the digest. Wait out the second first.
  (settle (os/time))
  (sh dir mutation)
  (tree-digest dir))

(defn row-holds [root name mutation expected]
  (def dir (temp-dir))
  (prepare root dir)
  (sh dir mutation)
  (def [code out] (run dir ["janet" "scripts/lint-ratchet.janet"]))
  (rm-rf dir)

  # A row asserts the *guard's* verdict. The copy has no build output, so a
  # whole-tree review reports unrelated findings that have nothing to do with the
  # mutation. What is under test is whether the baseline raise was judged as
  # adoption or loosening, and that is carried by the `raises ... over` line alone.
  (def guard
    (first (filter |(has? "raises" $) (string/split "\n" out))))

  (if (string/has-prefix? "!" expected)
    (if guard
      (do (broke (string name " — the guard fired when it should have allowed adoption"))
          (print (string "        " guard)))
      (held name))
    (if (and guard (has? (string/slice expected 0 (length expected)) guard))
      (held name)
      (do
        (broke (string name " — expected the guard to say: " expected))
        (indent-lines out 4)))))

(defn row-shows [root name command expected]
  (def dir (temp-dir))
  (prepare root dir)
  (def [code out] (sh dir command))
  (rm-rf dir)
  (if (has? expected out)
    (held name)
    (do
      (broke (string name " — expected output matching: " expected))
      (indent-lines out 6))))

(defn row-green [root name mutation]
  (def dir (temp-dir))
  (prepare root dir)
  (sh dir mutation)
  (def [code out] (run-gate dir))
  (rm-rf dir)
  (if (= code 0)
    (held name)
    (do
      (escaped (string name " — the gate went RED on code that is correct"))
      (indent-lines out 4))))

(defn row-one [root name mutation expected]
  (def dir (temp-dir))
  (prepare root dir)
  (def before (tree-digest dir))
  (def after (mutate-and-digest dir mutation))
  (when (= before after)
    (rm-rf dir)
    (escaped (string name " — DEAD ROW: the mutation changed no file, so the "
                        "verdict is meaningless"))
    (break nil))
  (def [code out] (run-gate dir))
  (rm-rf dir)

  # **The gate must have FAILED. A matching string is not enough.**
  #
  # `verify.janet` prints `PASS Factory.NoRawStyle fires on
  # src/Violations/Style.elm` from check 3 on every run, green or not. Rows whose
  # expected string is a rule name were therefore satisfied by a *passing* gate —
  # which is why a no-op mutation reported CAUGHT while `verify` exited 0 having
  # caught nothing. The exit code is the only honest signal that the mutation was
  # detected at all; the string only says *which* check noticed.
  (cond
    (= code 0)
      (do
        (escaped (string name " — the gate stayed GREEN: the mutation was not "
                            "detected at all"))
        (indent-lines (string/join (filter |(has? "FAIL" $) (string/split "\n" out)) "\n") 3))

    (not (has? expected out))
      # **Distinguish "the rule missed it" from "the gate never got to judge".**
      #
      # Before check 0 existed, a copy had no `.elm-pages/`, so `elm-review` could
      # not resolve `app/` and errored out with `NoUnused.*` noise. A row then
      # printed "ESCAPED" and blamed the rule for a harness that never ran it. An
      # escape claim that is really an environment failure is worse than a red row:
      # it invites someone to weaken a check that is fine.
      (if (has? "could not run" out)
        (escaped (string name " — INCONCLUSIVE: the gate could not run (see check 0)"))
        (escaped (string name " — expected failure matching: " expected)))
      (indent-lines (string/join (filter |(string/find "FAIL" $) (string/split "\n" out)) "\n") 4)

    (caught name)))

(defn row-user-break [root name mutation expected]
  (def dir (temp-dir))
  (prepare root dir)
  (def before (tree-digest dir))
  (def after (mutate-and-digest dir mutation))
  (when (= before after)
    (rm-rf dir)
    (escaped (string name " — DEAD ROW: the mutation changed no file, so the "
                        "verdict is meaningless"))
    (break nil))
  (def [code out] (run-gate dir))
  (rm-rf dir)

  (cond
    (= code 0) (escaped (string name " — the gate stayed GREEN on a user-visible break"))

    # A red gate is not enough: name the check, so a copy-only build failure
    # cannot stand in for a test that actually caught the behaviour.
    (or (has? "elm-pages build failed" out) (has? "dist/api-patterns.json missing" out))
      (escaped (string name " — INCONCLUSIVE: the copy failed to build; no test "
                          "judged the mutation"))

    (has? expected out) (caught name)

    (do
      (escaped (string name " — the gate failed, but not for " expected))
      (indent-lines out 3))))

# ===========================================================================
# The table.
# ===========================================================================
#
# Each mutation writes a violation into the *product*, not into `canary/`:
# canaries are already known to fail, so mutating them proves nothing about
# whether the rules hold on `src/`.
#
# `kind` selects the verdict above:
#   "one"        the gate must fail, and the failure must name `expected`
#   "holds"      the guard must allow the change (`expected` starting `!` means
#                "must be silent")
#   "shows"      the command must print `expected`
#   "green"      the gate must stay green
#   "user-break" the gate must fail, for a behavioural reason, naming `expected`
#
# **Never call `sed -i` here.** BSD (macOS) takes `sed -i '' expr file`; GNU
# (Linux, and therefore CI) takes `sed -i expr file` and rejects the empty-string
# argument as a script. Rows written on a Mac looked correct locally and silently
# did nothing in CI: nine of them used BSD syntax, three escaped loudly and the
# rest passed for unrelated reasons. A mutation that no-ops is not a mutation.
# Call `mutate '<expr>' <file>` instead, which writes through a temp file and
# behaves identically on both. Check 23 in `doc-integrity.janet` enforces it.
(def rows
  @[
  @["user-break" "a price loses its sign" "python3 - <<'EOF'\np = \"src/Domain/Money.elm\"\ns = open(p).read()\ns = s.replace(\"if value < 0 then\", \"if False then\", 1)\nopen(p, \"w\").write(s)\nEOF" "elm-test failed: formats a negative amount with a leading sign"]
  @["user-break" "a control labelled Buy again does nothing" "python3 - <<'EOF'\np = \"src/Page/OrderDetail.elm\"\ns = open(p).read()\ns = s.replace(\"            ( withDetail model (buyAgain model.orderDetail.quantity), Cmd.none )\",\n              \"            ( model, Cmd.none )\")\nopen(p, \"w\").write(s)\nEOF" "elm-test failed: buying after typing a quantity records the order and says so"]
  @["one" "framework code generation blocked" "rm -rf .elm-pages && printf \"not a directory\\n\" > .elm-pages" "did not produce .elm-pages/Main.elm"]
  @["one" "raw style in a page" "printf \"\\n\\nsideEffect : Html.Html msg\\nsideEffect =\\n    Html.div [ Html.Attributes.style \\\"margin\\\" \\\"13px\\\" ] []\\n\" >> src/Page/Home.elm\n   mutate \"s|^import Design.Tokens as Tokens|import Design.Tokens as Tokens\\nimport Html\\nimport Html.Attributes|\" src/Page/Home.elm" "Factory.NoRawStyle"]
  @["one" "generic attribute constructor" "cat > src/Leak.elm <<'EOF'\nmodule Leak exposing (leak)\n\nimport Html\nimport Html.Attributes as Attr\n\n\nleak : Html.Html msg\nleak =\n    Html.div [ Attr.attribute \"style\" \"margin: 13px\" ] []\nEOF" "Factory.NoRawStyle"]
  @["one" "a raw style laundered through a helper binding" "cat > src/Leak.elm <<'EOF'\nmodule Leak exposing (leak)\n\nimport Html exposing (Html)\nimport Html.Attributes as Attr\n\n\nlaundered : Html.Attribute msg\nlaundered =\n    Attr.style \"margin\" \"13px\"\n\n\nleak : Html msg\nleak =\n    Html.div [ laundered ] [ Html.text \"x\" ]\nEOF" "Factory.NoRawStyle"]
  @["one" "hand-written stylesheet" "echo \"body { color: red }\" > leaked.css" "hand-written stylesheet"]
  @["one" "nested child message" "cat > src/Child.elm <<'EOF'\nmodule Child exposing (Action(..))\n\n\ntype Action\n    = ClickedChild\nEOF\n   cat > src/Nest.elm <<'EOF'\nmodule Nest exposing (Msg(..))\n\nimport Child\n\n\ntype Msg\n    = GotChild Child.Action\nEOF" "Factory.NoChildMessage"]
  @["one" "route-local state machine" "cat > app/Route/Leak.elm <<'EOF'\nmodule Route.Leak exposing (ActionData, Data, Model, Msg, RouteParams, route)\n\nimport BackendTask exposing (BackendTask)\nimport FatalError exposing (FatalError)\nimport Head\nimport RouteBuilder exposing (StatefulRoute, App)\n\n\ntype alias RouteParams =\n    {}\n\n\ntype alias Data =\n    {}\n\n\ntype alias ActionData =\n    {}\n\n\ntype Model\n    = Model String\n\n\ntype Msg\n    = Clicked\n\n\nroute : StatefulRoute RouteParams Data ActionData Model Msg\nroute =\n    RouteBuilder.single { head = \\_ -> [], data = BackendTask.succeed Data }\n        |> RouteBuilder.buildWithLocalState\n            { view = \\_ _ _ -> { title = \"x\", body = [] }\n            , update = \\_ _ _ m -> ( m, Cmd.none )\n            , init = \\_ _ -> ( Model \"\", Cmd.none )\n            , subscriptions = \\_ _ _ _ -> Sub.none\n            }\nEOF" "Factory.NoRouteState"]
  @["one" "unexposed domain constructor becomes exposed" "mutate \"s|^module Domain.Email exposing|module Domain.Email exposing (Email(..)) exposing|\" src/Domain/Email.elm\n   mutate \"s|^module Domain.Email exposing (Email(..)) exposing.*|module Domain.Email exposing (Email(..), EmailError(..), fromString, toString)|\" src/Domain/Email.elm" "Factory.OpaqueDomain"]
  @["one" "raw asset path" "cat > src/Leak.elm <<'EOF'\nmodule Leak exposing (leak)\n\nimport Html\nimport Html.Attributes as Attr\n\n\nleak : Html.Html msg\nleak =\n    Html.img [ Attr.src \"/images/icon-png.png\" ] []\nEOF" "Factory.NoRawAssetPath"]
  @["one" "deleted rule from the registry" "python3 - <<'EOF'\nimport json\np = \"review/rule-registry.json\"\nd = json.load(open(p))\nd[\"rules\"] = [r for r in d[\"rules\"] if r[\"id\"] != \"Factory.NoDeadMessage\"]\nopen(p, \"w\").write(json.dumps(d, indent=2) + \"\\n\")\nEOF" "registry|NoDeadMessage"]
  @["one" "rule removed from ReviewConfig" "mutate \"/, Factory.NoDeadMessage.rule/d\" review/src/ReviewConfig.elm" "NoDeadMessage|removing"]
  @["one" "canary deleted" "rm -f canary/src/Violations/Dead.elm" "Factory.NoDeadMessage names canary|does not exist"]
  @["one" "silencing an application directory" "mutate \"s|    \\[ \\\"src/Api\\\"|    [ \\\"src/Page\\\"|\" review/src/ReviewConfig.elm" "inside source directory|silenc"]
  @["one" "declared API route with no body" "python3 - <<'EOF'\np = \"app/Api.elm\"\ns = open(p).read()\ns = s.replace(\n    \"ApiRoute.succeed\",\n    \"ApiRoute.preRender (\\\\\\\\_ -> BackendTask.succeed []) |> ApiRoute.literal \\\"api\\\" |> ApiRoute.slash |> ApiRoute.literal \\\"ghost\\\" |> ApiRoute.preRender (\\\\\\\\_ -> BackendTask.succeed []) |> ApiRoute.single\",\n    1,\n)\nopen(p, \"w\").write(s)\nEOF" "API route|produced a real"]
  @["one" "stale add-a-page recipe" "python3 - <<'EOF'\nimport re\np = \"src/Design/Tokens.elm\"\ns = open(p).read()\n# Remove the `textInput` export and its definition, whichever line layout\n# elm-format chose. Anchoring on \", textInput)\" was format-dependent: elm-format\n# rewrote the exposing list onto one long line and the mutation silently matched\n# nothing, which the harness reported as a DEAD ROW — the correct verdict.\ns = re.sub(r\",\\s*textInput\\b\", \"\", s, count=1)\nopen(p, \"w\").write(s)\nEOF" "Tokens.textInput"]
  @["one" "a doc link to a heading that was renamed" "printf \"\\nSee [nowhere](#this-heading-does-not-exist).\\n\" >> docs/GATE.md" "is not a heading in that page"]
  @["one" "a doc citing an ADR number that was never written" "printf \"\\nSee ADR 0099 for the reasoning.\\n\" >> docs/GATE.md" "cites ADR 0099, which does not exist"]
  @["one" "a harness row written with the non-portable sed spelling" "printf \"%s\\n\" \"run_one x sed -i \\\"\\\" \\\"s|a|b|\\\" src/x.elm y\" >> scripts/self-test.janet" "calls `sed -i`, which no-ops on Linux"]
  @["one" "comment reintroduced in a clean file" "printf \"\\n-- a new comment\\n\" >> src/Page/Home.elm" "Factory.NoComment"]
  @["one" "allowlist entry with no comment behind it" "python3 - <<'EOF'\np = \"review/src/Factory/NoComment.elm\"\ns = open(p).read()\ns = s.replace(\"allowlist =\\n    []\", \"allowlist =\\n    [ \\\"src/Catalog.elm\\\" ]\", 1)\nopen(p, \"w\").write(s)\nEOF" "no comments left"]
  @["one" "glossary forgetting a domain type" "python3 - <<'EOF'\nbody = open(\"GLOSSARY.md\").read()\nkept = [\n    line for line in body.split(\"\\n\")\n    if not line.startswith(\"| **Money**\")\n]\nopen(\"GLOSSARY.md\", \"w\").write(\"\\n\".join(kept))\nEOF" "GLOSSARY.md does not name"]
  @["one" "glossary type with its approval citation stripped" "python3 - <<'EOF'\nimport re\nbody = open(\"GLOSSARY.md\").read()\nbody = re.sub(r\" Approved: [^|]*\\|\", \" |\", body)\nopen(\"GLOSSARY.md\", \"w\").write(body)\nEOF" "without an Approved: citation"]
  @["one" "a duplicate ADR number" "python3 - <<'EOF'\nimport os, re\n\nnames = sorted(\n    name for name in os.listdir(\"docs/adr\")\n    if re.match(r\"^\\d{4}-\", name)\n)\nfirst = names[0]\nnumber = first.split(\"-\", 1)[0]\nopen(f\"docs/adr/{number}-second-claim.md\", \"w\").write(\n    open(f\"docs/adr/{first}\").read()\n)\nEOF" "both claim"]
  @["one" "an ADR number skipped" "python3 - <<'EOF'\nimport os, re\n\nnames = sorted(\n    name for name in os.listdir(\"docs/adr\")\n    if re.match(r\"^\\d{4}-\", name)\n)\nhighest = names[-1]\nnumber, rest = highest.split(\"-\", 1)\nnew_number = f\"{int(number) + 1:04d}\"\nnew_name = f\"{new_number}-{rest}\"\n\nos.rename(f\"docs/adr/{highest}\", f\"docs/adr/{new_name}\")\nbody = open(\"docs/adr/README.md\").read()\nbody = body.replace(f\"({highest})\", f\"({new_name})\")\nopen(\"docs/adr/README.md\", \"w\").write(body)\nEOF" "is missing"]
  @["one" "a lint violation grown past the baseline" "printf \"\\n\\nunusedValue : Int\\nunusedValue =\\n    1\\n\" >> src/Page/Home.elm" "lint baseline grew"]
  @["one" "a silenced directory with no stated reason" "python3 - <<'EOF'\np = \"review/src/ReviewConfig.elm\"\ns = open(p).read()\ns = s.replace(\"    [ \\\"src/Api\\\"\", \"    [ \\\"src/Sneaky\\\"\\n    , \\\"src/Api\\\"\", 1)\nopen(p, \"w\").write(s)\nEOF" "has no row explaining why"]
  @["one" "the baseline file itself raised to swallow a violation" "git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm base\n   python3 - <<'EOF'\nimport json\npath = \"review/lint-baseline.json\"\nd = json.load(open(path))\nd[\"src/Page/Home.elm NoUnused.Variables\"] = 5\njson.dump(d, open(path, \"w\"), indent=2)\nEOF" "raises src/Page/Home.elm"]
  @["holds" "adopting a rule records its findings without tripping the guard" "git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm base\n   python3 - <<'EOF'\nimport json\njson.dump({\"src/Page/Home.elm NoMissingTypeAnnotationInLetIn\": 2},\n          open(\"review/lint-baseline.json\", \"w\"), indent=2)\nEOF" "!adoption"]
  @["holds" "raising a count for a rule that is already on is refused" "git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm base\n   python3 - <<'EOF'\nimport json\njson.dump({\"src/Page/Home.elm NoUnused.Variables\": 2},\n          open(\"review/lint-baseline.json\", \"w\"), indent=2)\nEOF" "raises src/Page/Home.elm"]
  @["shows" "a stage with too few runs is reported unjudged, not as passing" "git init -q .\n   for i in 1 2 3; do janet scripts/budget.janet record verify 1000 >/dev/null; done\n   janet scripts/budget.janet 2>&1 || true" "verify        3 run(s)   unjudged"]
  @["shows" "an over-budget stage is named and the report still exits 0" "git init -q .\n   d=$(git rev-parse --git-common-dir)\n   : > \"$d/verify-times.log\"\n   for i in $(seq 30); do janet scripts/budget.janet record verify 60000 >/dev/null; done\n   out=$(janet scripts/budget.janet); code=$?\n   if printf \"%s\" \"$out\" | grep -q \"RESULT: FAIL (verify over budget)\" && [ \"$code\" = \"0\" ]; then\n     echo \"NAMED-OVER-AND-EXITED-ZERO\"\n   else\n     echo \"named=$(printf \"%s\" \"$out\" | grep -c \"over budget\") exit=$code\"\n   fi" "NAMED-OVER-AND-EXITED-ZERO"]
  @["one" "a past ADR edited instead of appended to" "git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm base\n   mutate \"s|^## Decision|## Decided|\" docs/adr/0001-one-flat-model.md" "edits an existing ADR"]
  @["one" "a stated reason whose exemption was removed" "mutate \"s|    , \\\"gen\\\"||\" review/src/ReviewConfig.elm" "does not ignore it"]
  @["user-break" "state left stale across a successful save" "mutate \"s|email = Just email, draft = \\\"\\\", error = Nothing|email = Just email, draft = \\\"\\\"|\" src/Page/Account.elm" "elm-test failed: a failed save, a successful save and a sign-out leave no error on screen"]
  @["one" "a control relabelled to promise something it does not do" "mutate \"s|Save\\\"|Delete account\\\"|\" src/Page/Account.elm" "a control's label is not asserted"]
  @["one" "a doc row count that drifts from the harness" "python3 - <<'EOF'\nimport re\np = \"docs/GUARANTEES.md\"\ns = open(p).read()\nm = re.search(r\"(\\d+) rows\", s)\ns = s.replace(f\"{m.group(1)} rows\", f\"{int(m.group(1)) - 1} rows\", 1)\nopen(p, \"w\").write(s)\nEOF" "GUARANTEES.md claims"]
  @["one" "the shell is given a message it could send" "python3 - <<'EOF'\np = \"app/Shared.elm\"\ns = open(p).read()\ns = s.replace(\"type alias Msg =\\n    Never\", \"type alias Msg =\\n    ()\", 1)\nopen(p, \"w\").write(s)\nEOF" "elm-test did not compile: the type-level guard fired"]
  @["one" "a class list computed with List.map" "mutate \"s|\\[ classes \\[ Tw.min_h_screen, Tw.bg_simple Theme.canvas, Tw.text_simple Theme.ink \\] \\]|[ classes (List.map identity [ Tw.min_h_screen ]) ]|\" src/Design/Tokens.elm" "Factory.ClassesAreLiteral"]
  @["one" "a class list built by appending two lists" "mutate \"s|        \\[ classes$|        [ classes ([] ++ [])$|\" src/Design/Tokens.elm" "Factory.ClassesAreLiteral"]
  @["one" "a literal class that names no utility, so Tailwind emits no rule" "mutate \"s|classes \\[ Tw.min_h_screen, Tw.bg_simple Theme.canvas, Tw.text_simple Theme.ink \\]|classes [ Tw.min_h_screen, Tw.bg_simple Theme.canvas, Tw.text_simple Theme.ink, Tw.raw \\\"bg-nonexistent\\\" ]|\" src/Design/Tokens.elm" "has no `.bg-nonexistent` rule"]
  @["one" "a raw class outside the sanctioned token module" "mutate \"s|Tw.text_3xl|Tw.raw \\\"text-4xl\\\"|\" src/Design/Tokens.elm\n   mutate \"s|^import Html exposing (Html)|import Html exposing (Html)\\nimport Tailwind as Tw|\" src/Page/Home.elm\n   mutate \"s|                    Tokens.p \\\"Loading…\\\"|                    Html.div [ Tw.classes [ Tw.raw \\\"flex\\\" ] ] [ Tokens.p \\\"Loading…\\\" ]|\" src/Page/Home.elm" "is the escape hatch, and it belongs in `Design.Tokens`"]
  @["one" "the stylesheet scan re-enabled, so the generated catalog ships" "mutate \"s|@import \\\"tailwindcss\\\" source(none);|@import \\\"tailwindcss\\\";|\" app/style.css" "unrendered classes exceed"]
  @["one" "a second hand-written stylesheet" "printf \"body { color: red; }\\n\" > app/extra.css" "hand-written stylesheet app/extra.css"]
  @["one" "the safelist names a class Tailwind refuses, so a token styles nothing" "mutate \"s|Tw.min_h_screen, Tw.bg_simple Theme.canvas|Tw.min_h_screen, Tw.bg_simple Theme.canvas, Tw.raw \\\"not-a-utility\\\"|\" src/Design/Tokens.elm" "safelist class(es) produced no rule"]
  @["one" "a raw literal spelled twice inside the token module" "mutate \"s|\\\\[ Tw.raw \\\"max-w-shell\\\"|\\\\[ Tw.raw \\\"max-w-shell\\\"\\\\n            , Tw.raw \\\"max-w-shell\\\"|\" src/Design/Tokens.elm" "is spelled 2 times"]
  @["one" "the raw hatch reached through an unqualified import" "mutate \"s|import Html exposing (Html)|import Html exposing (Html)\\nimport Tailwind exposing (Tailwind, raw)|\" src/Page/Home.elm\n   mutate \"s|        \\\\[ Tokens.h1 \\\"Orders\\\"|        [ Tokens.h1 \\\"Orders\\\"\\n        , Tokens.p (raw \\\"smuggled\\\")|\" src/Page/Home.elm" "is the escape hatch, and it belongs in `Design.Tokens`"]
  @["one" "the raw hatch reached through a second module alias" "mutate \"s|import Html exposing (Html)|import Html exposing (Html)\\nimport Tailwind as T exposing (raw)|\" src/Page/Home.elm\n   mutate \"s|        \\\\[ Tokens.h1 \\\"Orders\\\"|        [ Tokens.h1 \\\"Orders\\\"\\n        , Tokens.p (T.raw \\\"smuggled\\\")|\" src/Page/Home.elm" "is the escape hatch, and it belongs in `Design.Tokens`"]
  @["green" "the tree as shipped is green" "true" ""]
  @["green" "a second, distinct raw literal inside the budget stays green" "mutate \"s|\\\\[ Tw.raw \\\"max-w-shell\\\"|\\\\[ Tw.raw \\\"max-w-shell\\\"\\n            , Tw.raw \\\"max-w-prose\\\"|\" src/Design/Tokens.elm" ""]
  @["green" "an identifier that merely spells raw is not a use of the hatch" "mutate \"s|^import Shared.RemoteData as RemoteData|import Shared.RemoteData as RemoteData\\n\\n\\nrawWidth : String\\nrawWidth =\\n    \\\"w-full\\\"|\" src/Page/Home.elm\n   mutate \"s|                    Tokens.p \\\"Loading…\\\"|                    Tokens.p (rawWidth ++ \\\"Loading…\\\")|\" src/Page/Home.elm" ""]
  @["one" "the stylesheet loaded from a link instead of the bundle" "mutate \"s|</script>|</script>\\n<link rel=\\\"stylesheet\\\" href=\\\"/app/style.css\\\" />|\" elm-pages.config.mjs" "injects a stylesheet <link>"]
  ])

(defn main [& args]
  (def argv (slice args 1))
  (var filter "")
  (var shard-index -1)
  (var shard-count 1)
  (var i 0)
  (while (< i (length argv))
    (def arg (get argv i))
    (cond
      (= arg "--shard")
        (do
          (def spec (get argv (inc i)))
          (def parts (string/split "/" (or spec "")))
          (def n (if (= (length parts) 2) (scan-number (get parts 0)) nil))
          (def m (if (= (length parts) 2) (scan-number (get parts 1)) nil))
          (when (or (not n) (not m) (< m 1) (< n 1) (> n m))
            (eprint (string "self-test: bad --shard " (or spec "") " (want N/M with 1 <= N <= M)"))
            (os/exit 2))
          (set shard-index (- n 1))
          (set shard-count m)
          (set i (+ i 2)))
      (do (set filter arg) (++ i))))

  (def root (s/abs ""))
  (def sections
    @{"user-break" "A user-visible break turns the gate red"
      "one" "Documented evasions, each asserted to be caught"
      "holds" "Legitimate moves, each asserted to hold"
      "shows" "Invariants that are reported rather than refused"
      "green" "Correct trees, each asserted to stay green"})

  (var current "")
  (each [kind name mutation expected] rows
    # Rows claim a slot in definition order, and a row that is filtered out must
    # not consume a slot: `--shard` partitions the work, and a filter narrows it
    # without changing which shard a row lands in.
    (def mine (if (= shard-count 1) 0 (% slot shard-count)))
    (++ slot)
    (def runnable
      (and (or (= shard-count 1) (= mine shard-index))
           (or (= (length filter) 0) (string/find filter name))))
    (when runnable
      (when (not= (get sections kind "") current)
        (set current (get sections kind ""))
        (note current))
      (case kind
        "one" (row-one root name mutation expected)
        "holds" (row-holds root name mutation expected)
        "shows" (row-shows root name mutation expected)
        "green" (row-green root name mutation)
        "user-break" (row-user-break root name mutation expected)
        (escaped (string name " — unknown row kind " kind)))))

  (note "Result")
  (if (= failures 0)
    (print "  \e[32mEvery documented evasion was caught by the gate, for the stated reason.\e[0m")
    (print "  \e[31mAt least one evasion escaped. The gate is weaker than the docs claim.\e[0m"))
  (os/exit (if (= failures 0) 0 1)))
