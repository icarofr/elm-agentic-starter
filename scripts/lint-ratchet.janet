#!/usr/bin/env janet
# Per-(file, rule) lint ratchet for elm-review.
#
# Model: cookout's `scripts/lint-ratchet.ts` + `lint-baseline.json`. A single
# global ceiling is gameable: a new violation in one file can be paid for by
# deleting a comment in another. Keyed on `"<file> <rule>"`, a violation can only
# be fixed where it is.
#
# The baseline may only shrink. Every count in the working tree must be a subset
# of the baseline, with no count higher than its recorded value, and no key the
# baseline does not have.
#
# Usage:
#     janet scripts/lint-ratchet.janet --write        # rewrite from current state
#     janet scripts/lint-ratchet.janet                # check
#     janet scripts/lint-ratchet.janet --base=origin/main
#
# Exit codes: 0 no violation grew, 1 it did, 2 the report could not be parsed.

(import ./janet/lib/support :prefix "s/")
(import ./janet/lib/json :prefix "j/")

(def BASELINE "review/lint-baseline.json")

(defn review-report
  "Counts of `(path rule) -> n` from elm-review over the application.

  Deliberately excludes `canary/`: those violations are intentional, and a
  ratchet over deliberate violations would only track the canary's size. The
  canary's job is gate check 3 (does the rule fire), not this."
  []
  (def handle (os/spawn ["npx" "elm-review" "--config" "review" "--report" "json"]
                        :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (def err (:read (get handle :err) :all))
  (def code (:wait handle))
  # elm-review exits non-zero when it finds errors. A parse failure is the real
  # failure; the exit code is not.
  (def report (try (j/decode out)
                   ([e]
                    (print "lint-ratchet: could not parse the elm-review report")
                    (print (string "  exit=" code))
                    (print (string "  " (string/slice (or err "") 0 (min 400 (length (or err ""))))))
                    (os/exit 2))))
  (def counts @{})
  (each entry (or (get report "errors") @[])
    (each finding (or (get entry "errors") @[])
      (def key (string (get entry "path") " " (get finding "rule")))
      (put counts key (inc (or (get counts key) 0)))))
  counts)

(defn read-baseline []
  (def text (s/slurp-maybe BASELINE))
  (if text (try (j/decode text) ([_] nil)) nil))

(defn git-show
  "Contents of a path at `ref`, or nil when it cannot be read."
  [ref path]
  (def handle (os/spawn ["git" "show" (string ref ":" path)]
                        :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (def code (:wait handle))
  (if (= code 0) out nil))

(defn baseline-at [ref]
  (def text (git-show ref BASELINE))
  (if text (try (j/decode text) ([_] nil)) nil))

(def config-block
  # `config : List Rule` … `config =` then everything up to a blank line.
  (peg/compile ~(* "\nconfig" (any (set " \t")) ":" (any (set " \t"))
                   "List Rule" "\nconfig" (any (set " \t")) "="
                   (capture (any 1)))))

(def rule-id
  # A capitalised dotted id, as Elm spells a qualified value.
  (peg/compile ~(* (capture (* (range "AZ") (any (+ (range "az") (range "AZ")
                                                    (range "09") "_"))
                               "." (* (range "AZ") (any (+ (range "az") (range "AZ")
                                                           (range "09") "_"))))))))

(defn- find-all
  "Every capture of `grammar` in `text`. A peg is anchored at the index it is
  given: try at each index, and on a match jump past the captured id so a suffix
  of the same id (`Unused.Modules` inside `NoUnused.Modules`) is not re-found."
  [grammar text]
  (def out @[])
  (var from 0)
  (while (< from (length text))
    (def m (peg/match grammar text from))
    (if m
      (do
        (def id (first m))
        (array/push out id)
        (set from (+ from (length id))))
      (++ from)))
  out)

(defn rules-on
  "The rule ids `ReviewConfig` actually enabled at `ref`.

  Reads the `config` list, not `requiredRuleIds`: the latter names only the
  factory rules the registry owns, and a vendored rule such as
  `NoUnused.Variables` is on without appearing there. Using the narrower list
  would classify every vendored rule as \"newly adopted\" and let a real
  loosening through."
  [ref]
  (def ids @{})
  (def text (git-show ref "review/src/ReviewConfig.elm"))
  (when text
    # Anchor on `config =` first: a peg is anchored at the index it is given, so
    # matching `config-block` at byte 0 never finds the declaration mid-module.
    (def at (string/find "\nconfig" text))
    (when at
      (def body (first (peg/match config-block text at)))
      (when body
        (each id (find-all rule-id body)
          (put ids id true)))))
  ids)

(defn main [& args]
  (def argv (slice args 1))
  (def writing (s/in-set? "--write" argv))
  (def counts (review-report))

  (if writing
    (do
      (with [handle (file/open BASELINE :w)]
        (file/write handle (j/encode counts)))
      (print (string "OK wrote " BASELINE ": " (length counts) " key(s)"))
      (return 0)))

  (def baseline (read-baseline))
  (unless baseline
    (print (string "FAIL " BASELINE " is missing. Restore it from git; it is never deleted."))
    (os/exit 1))

  (def problems @[])
  # A key present now and absent from the baseline is a new violation. A key
  # whose count rose above the baseline is a raised violation. A key absent now
  # is fine: that is the ratchet working.
  (eachp [key count] counts
    (def allowed (or (get baseline key) 0))
    (when (> count allowed)
      (array/push problems (string key ": " count " (baseline allows " allowed ")"))))

  # The baseline file must not be raised behind the reviewer's back: a count that
  # grows between one commit and the next, for a rule that was already on, is a
  # loosening wearing a shrink's clothes.
  #
  # The guard is keyed on the *rule set*, not the file alone. A count for a rule
  # the base ref did not run at all is an adoption, the one legitimate way the
  # baseline grows (ADR 0015). Without that distinction `--write` could never
  # record anything, making adoption impossible and leaving the ratchet no job.
  (var base nil)
  (each arg argv
    (when (string/has-prefix? "--base=" arg)
      (set base (string/slice arg (length "--base=")))))
  (unless base
    (each candidate ["origin/main" "main" "HEAD"]
      (when (baseline-at candidate)
        (set base candidate)
        (break))))
  (when base
    (def committed (baseline-at base))
    (when committed
      (def rules-then (rules-on base))
      (eachp [key count] baseline
        (def allowed (or (get committed key) 0))
        (when (> count allowed)
          (def rule (last (string/split " " key)))
          (when (get rules-then rule)
            (array/push problems
                        (string BASELINE " raises " key " to " count " over "
                                base " (allows " allowed "); fix the code instead")))))))

  (when (> (length problems) 0)
    (print "FAIL the lint baseline grew. Fix the code, do not raise the baseline:")
    (each problem problems (print (string "  " problem)))
    (os/exit 1))

  # Report what shrank, so the ratchet's progress is visible rather than silent.
  (def shrunk (filter |(not (get counts $)) (keys baseline)))
  (when (> (length shrunk) 0)
    (print (string "OK " (length shrunk) " key(s) cleaned; run --write to lock the shrink in")))
  (print (string "OK no violation grew (" (length counts) " key(s) against a "
                 (length baseline) " baseline)")))