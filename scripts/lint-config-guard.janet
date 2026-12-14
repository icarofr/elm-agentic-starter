#!/usr/bin/env janet
# The diff-based config guard: loosening is a reviewed act, not a quiet edit.
#
# WHY THIS EXISTS, NEXT TO THE STATE-BASED GUARD
#
# `scripts/verify.janet` check 5 already refuses the *spellings* of silencing it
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
# Usage:
#     janet scripts/lint-config-guard.janet [base]
#
# Exit codes: 0 pass or skip, 1 loosening without approval, 2 cannot evaluate.

(import ./janet/lib/support :prefix "s/")
(import ./janet/lib/json :prefix "j/")

# ---- process helpers ------------------------------------------------------

(defn run
  "Run `argv`; return [exit-code stdout stderr]."
  [argv]
  (def handle (os/spawn argv :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (def err (:read (get handle :err) :all))
  (def code (:wait handle))
  [code (or out "") (or err "")])

(defn git-show
  "Contents of `path` at `rev`, or nil when git cannot show it."
  [rev path]
  (def [code out _] (run ["git" "show" (string rev ":" path)]))
  (if (= code 0) out nil))

(defn merge-base [base]
  (def [code out _] (run ["git" "merge-base" base "HEAD"]))
  (if (= code 0) (string/trim out) nil))

(defn extract-code []
  (def [code out _] (run ["git" "rev-parse" "HEAD"]))
  (if (= code 0) (string/trim out) ""))

(defn trailer
  "The last `Lint-approved-by:` value in the commit messages of `range`, or nil.

  Read from history rather than a file, so the approval lives with the change and
  cannot be silently dropped."
  []
  nil)

(defn git-log-body [range]
  (def [code out _] (run ["git" "log" "--format=%B" range]))
  (if (= code 0) out ""))

(defn approved-by
  "The last `Lint-approved-by: <non-space>` line in the range, case-insensitively.

  Returns the **whole line**, not just the name: the shell version greps and takes
  `tail -1`, so the verdict echoes what the commit said rather than re-rendering
  it. Matching that is what keeps the two implementations' output identical."
  [range]
  (var found nil)
  (each line (string/split "\n" (git-log-body range))
    (def trimmed (string/triml line))
    (def lowered (string/ascii-lower trimmed))
    (when (string/has-prefix? "lint-approved-by:" lowered)
      (def value (string/triml (string/slice trimmed (length "lint-approved-by:"))))
      (when (and (> (length value) 0)
                 (not (or (= " " (string/slice value 0 1))
                          (= "\t" (string/slice value 0 1)))))
        (set found trimmed))))
  found)

# ---- counting -------------------------------------------------------------

(defn count-matches
  "Count occurrences of a literal `needle` in `text`, anywhere."
  [needle text]
  (var total 0)
  (var from 0)
  (var at (string/find needle text))
  (while at
    (++ total)
    (set from (+ at 1))
    (set at (string/find needle text from)))
  total)

(defn count-lines-starting [prefix text]
  (var total 0)
  (each line (string/split "\n" text)
    (when (string/has-prefix? prefix line) (++ total)))
  total)

(defn quoted-strings
  "Every `\"...\"` literal in `text`, in order."
  [text]
  (def out @[])
  (var from 0)
  (while true
    (def open-at (string/find "\"" text from))
    (if (not open-at) (break))
    (def close-at (string/find "\"" text (+ open-at 1)))
    (if (not close-at) (break))
    (array/push out (string/slice text (+ open-at 1) close-at))
    (set from (+ close-at 1)))
  out)

(defn rule-entries
  "How many `.rule` mentions `text` has — one per entry in `config`."
  [text]
  (var total 0)
  (var from 0)
  (while true
    (def at (string/find ".rule" text from))
    (if (not at) (break))
    (++ total)
    (set from (+ at 1)))
  total)

(defn factory-quoted-ids
  "Quoted `\"Factory.*\"` ids — the entries of `requiredRuleIds`."
  [text]
  (length (filter |(string/has-prefix? "Factory." $) (quoted-strings text))))

(defn ignored-entries
  "The entries of the `ignoredDirectories` list.

  Splits on the assignment then cuts at the first `]`, so the scan never runs
  into `config`, whose entries are not quoted strings for ignore purposes."
  [text]
  (def at (string/find "ignoredDirectories =" text))
  (unless at 0)
  (def after (string/slice text (+ at (length "ignoredDirectories ="))))
  (def close (string/find "]" after))
  (def body (if close (string/slice after 0 close) after))
  (length (quoted-strings body)))

# ---- comparison -----------------------------------------------------------

(defn main [& args]
  (def argv (slice args 1))
  (var base "")
  (if (> (length argv) 0)
    (set base (get argv 0))
    (do
      # Local and unknown-remote fallbacks, in order. A default of `origin/main`
      # alone silently skips on every repo whose branch is `master`, which is a
      # guard that reports SKIP and looks healthy — the failure this repo is
      # built to avoid.
      (def from-env (or (os/getenv "LINT_GUARD_BASE") nil))
      (def from-ci (let [ref (os/getenv "GITHUB_BASE_REF")]
                     (if (and ref (> (length ref) 0)) (string "origin/" ref) nil)))
      (set base (or from-env from-ci ""))
      (when (= (length base) 0)
        (each candidate ["origin/main" "origin/master" "main" "master" "HEAD~1"]
          (when (= (length base) 0)
            (def [code _ _] (run ["git" "rev-parse" "--verify" "--quiet" candidate]))
            (when (= code 0) (set base candidate)))))))

  (def [git-code _ _] (run ["git" "rev-parse" "--git-dir"]))
  (unless (= git-code 0)
    (print "SKIP not a git checkout")
    (break 0))

  (def mb (merge-base base))
  (unless mb
    (print (string "SKIP cannot compute a merge base against '" base
                   "' — nothing to compare"))
    (break 0))

  (when (= mb (extract-code))
    (print "SKIP HEAD is the merge base — no committed changes to compare")
    (print "     (this guard is CI-only by design; pass a base to run it locally:")
    (print "      janet scripts/lint-config-guard.janet origin/main)")
    (break 0))

  (def range (string mb "..HEAD"))
  (def approval (approved-by range))

  (def problems @[])
  (defn problem [msg] (array/push problems msg))
  (var checked 0)

  # ---- rule-registry.json: the canary surface ---------------------------
  (def registry-path "review/rule-registry.json")
  (def registry-old (git-show mb registry-path))
  (def registry-new (git-show "HEAD" registry-path))
  (when (and registry-old registry-new)
    (def o (try (j/decode registry-old) ([e] nil)))
    (def n (try (j/decode registry-new) ([e] nil)))
    (unless (and o n)
      (print (string "FAIL " registry-path " is not valid JSON on one side"))
      (break 2))
    (++ checked)
    (def old-rules (or (get o "rules") @[]))
    (def new-rules (or (get n "rules") @[]))
    (when (< (length new-rules) (length old-rules))
      (problem (string registry-path ": rule count dropped " (length old-rules)
                       " -> " (length new-rules))))

    # Canaries per rule id.
    (def old-canaries @{})
    (each rule old-rules
      (put old-canaries (get rule "id") (length (or (get rule "canaries") @[]))))
    (each rule new-rules
      (def before (get old-canaries (get rule "id")))
      (when (not (nil? before))
        (def after (length (or (get rule "canaries") @[])))
        (when (< after before)
          (problem (string registry-path ": " (get rule "id")
                           " canaries dropped " before " -> " after)))))

    # Removals of the guard-oriented buckets.
    (each bucket ["falsePositive" "knownLimit"]
      (var old-total 0)
      (each rule old-rules (set old-total (+ old-total (length (or (get rule bucket) @[])))))
      (var new-total 0)
      (each rule new-rules (set new-total (+ new-total (length (or (get rule bucket) @[])))))
      (when (< new-total old-total)
        (problem (string registry-path ": " bucket " entries dropped "
                         old-total " -> " new-total)))))

  # ---- ReviewConfig.elm: the rule set and the silence list --------------
  (def config-path "review/src/ReviewConfig.elm")
  (def config-old (git-show mb config-path))
  (def config-new (git-show "HEAD" config-path))
  (when (and config-old config-new)
    (++ checked)
    # Count *rule entries*, not the word `Rule`. The shell version counted
    # `\bRule\b`, which only matched the import alias, the silencing helper and
    # the `List Rule` annotation — so deleting an entry from `config` left the
    # count unchanged and the check reported OK. A count that cannot move when
    # the thing it counts is removed is the proxy failure mode, here inside the
    # guard itself.
    (def old-config (rule-entries config-old))
    (def new-config (rule-entries config-new))
    (when (< new-config old-config)
      (problem (string config-path ": rule entries dropped "
                       old-config " -> " new-config)))

    (def old-req (factory-quoted-ids config-old))
    (def new-req (factory-quoted-ids config-new))
    (when (< new-req old-req)
      (problem (string config-path ": requiredRuleIds dropped "
                       old-req " -> " new-req)))

    # Count the *entries in the list*, not the call site. The shell version
    # counted the helper's name, which appears once no matter how many
    # directories are silenced — so adding one to the list passed silently.
    (def old-ignored (ignored-entries config-old))
    (def new-ignored (ignored-entries config-new))
    (when (> new-ignored old-ignored)
      (problem (string config-path ": ignoredDirectories grew from "
                       old-ignored " to " new-ignored " entries"))))

  # ---- rendered-types.json: renderer triage -----------------------------
  (def rendered-path "review/rendered-types.json")
  (def rendered-old (git-show mb rendered-path))
  (def rendered-new (git-show "HEAD" rendered-path))
  (when (and rendered-old rendered-new)
    (def o (try (j/decode rendered-old) ([e] nil)))
    (def n (try (j/decode rendered-new) ([e] nil)))
    (unless (and o n)
      (print (string "FAIL " rendered-path " is not valid JSON on one side"))
      (break 2))
    (++ checked)
    # A bucket only counts as loosened if the *previous* file declared it. That
    # keeps a one-time schema change from reading as a hundred entries appearing
    # at once, while a genuine removal inside an existing bucket still trips.
    (each key ["ui" "svg" "html" "renderedTypes"]
      (when (get o key)
        (def before @{})
        (each item (or (get o key) @[]) (put before item true))
        (def after @{})
        (each item (or (get n key) @[]) (put after item true))
        (def dropped (filter |(not (get after $)) (sort (keys before))))
        (when (> (length dropped) 0)
          (problem (string rendered-path ": " key " dropped "
                           (string/join dropped ", "))))))
    (when (get o "nonRendering")
      (def before @{})
      (each item (or (get o "nonRendering") @[]) (put before item true))
      (def after @{})
      (each item (or (get n "nonRendering") @[]) (put after item true))
      (def gained (filter |(not (get before $)) (sort (keys after))))
      (when (> (length gained) 0)
        (problem (string rendered-path ": nonRendering gained "
                         (string/join gained ", ")
                         " — a renderer re-triaged as non-rendering is how the "
                         "declaration goes vacuous")))))

  # ---- the harness: the evasion table ------------------------------------
  #
  # The self-test table *is* the documentation of what the gate catches, so a
  # deleted row is a quietly weakened gate: the remaining rows still pass, the
  # suite is still green, and the evasion it no longer exercises is now
  # indistinguishable from one the gate catches. Counting rows here makes
  # removal a reviewed act, the same as deleting a rule.
  #
  # **The harness path is whichever exists.** The port renames the file, and a
  # guard keyed on the old name would silently stop counting rows on the new one
  # — a guard that reports SKIP is the failure this file documents.
  (def harness-path
    (cond (s/exists? "scripts/self-test.janet") "scripts/self-test.janet"
          (s/exists? "scripts/self-test.sh") "scripts/self-test.sh"
          nil))
  (when harness-path
    (def harness-old (git-show mb harness-path))
    (def harness-new (git-show "HEAD" harness-path))
    (when (and harness-old harness-new)
      (++ checked)
      (def old-rows (count-lines-starting "run_one " harness-old))
      (def new-rows (count-lines-starting "run_one " harness-new))
      (when (< new-rows old-rows)
        (problem (string harness-path ": self-test evasions dropped "
                         old-rows " -> " new-rows)))))

  # ---- the gate: the check count ----------------------------------------
  #
  # Same reasoning for the gate itself. Removing a whole check leaves a script
  # that still exits 0 on everything the remaining checks ask about. The count is
  # `note "N.` headings, which is how the gate names its checks; a check merged
  # into another must still raise this number or be approved.
  (def gate-path
    (cond (s/exists? "scripts/verify.janet") "scripts/verify.janet"
          (s/exists? "scripts/verify.sh") "scripts/verify.sh"
          nil))
  (when gate-path
    (def gate-old (git-show mb gate-path))
    (def gate-new (git-show "HEAD" gate-path))
    (when (and gate-old gate-new)
      (++ checked)
      (defn note-count [text]
        (var total 0)
        (each line (string/split "\n" text)
          (def trimmed (string/triml line))
          (def marker "(note \"")
          (when (string/has-prefix? marker trimmed)
            (def rest (string/slice trimmed (length marker)))
            (when (and (> (length rest) 1)
                       (not (nil? (string/find (string/slice rest 0 1) "0123456789")))
                       (= "." (string/slice rest 1 2)))
              (++ total))))
        total)
      (def old-checks (note-count gate-old))
      (def new-checks (note-count gate-new))
      (when (< new-checks old-checks)
        (problem (string gate-path ": gate checks dropped "
                         old-checks " -> " new-checks)))))

  # ---- elm.json: dependencies the triage is checked against -------------
  (def elm-old (git-show mb "elm.json"))
  (def elm-new (git-show "HEAD" "elm.json"))
  (when (and elm-old elm-new)
    (def o (try (j/decode elm-old) ([_] nil)))
    (def n (try (j/decode elm-new) ([_] nil)))
    (when (and o n)
      (++ checked)
      (def before (or (get (get o "dependencies") "direct") @{}))
      (def after (or (get (get n "dependencies") "direct") @{}))
      (def removed (filter |(not (get after $)) (sort (keys before))))
      (when (> (length removed) 0)
        (problem (string "elm.json: direct dependencies removed "
                         (string/join removed ", "))))))

  # ---- verdict ----------------------------------------------------------
  (if (and (> (length problems) 0) (not approval))
    (do
      (print "FAIL the guard surface was weakened without approval:")
      (each problem* problems (print (string "  - " problem*)))
      (print "")
      (print "If this is intended, amend or add a commit with the trailer:")
      (print "    Lint-approved-by: <your name or handle>")
      (print "")
      (print "If it is not intended, restore the removed rule/canary/triage entry.")
      (os/exit 1)))

  (if (> (length problems) 0)
    (do
      (print (string "OK loosening approved by `" approval "`"))
      (each problem* problems (print (string "  noted: " problem*)))
      (os/exit 0)))

  (print (string "OK no loosening across " checked " guard file(s) since "
                 (string/slice mb 0 (min 8 (length mb))))))