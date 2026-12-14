#!/usr/bin/env janet
# The change-scoped check: what the commit hook runs, and what you run while
# working. It selects the checks the diff reaches, reusing the same scripts as
# `verify.janet`, so a check cannot exist in one and not the other (ADR 0016).
#
# Fails closed: an unrecognised path runs everything (ADR 0016).
#
# Usage:
#     janet scripts/check.janet              # against origin/main, else HEAD^
#     janet scripts/check.janet --all        # everything, no selection
#     janet scripts/check.janet --base=<ref>
#
# Exit codes: 0 every selected check passed, 1 otherwise.

(import ./janet/lib/support :prefix "s/")

# ---- terminal ---------------------------------------------------------------

(defn colour [code text]
  (string "\e[" code "m" text "\e[0m"))

(defn red [text] (colour "31" text))
(defn green [text] (colour "32" text))

# ---- running --------------------------------------------------------------

(defn run
  "Run `argv` from the repo root; return [exit-code combined-output].

  `:wait` **returns** the exit code and does not store one on the handle, so it
  has to be captured — reading a slot afterwards answers nil and every command
  looks like it succeeded."
  [argv &opt cwd]
  (default cwd nil)
  (def full (if cwd
              (array/concat @["sh" "-c"] @[(string "cd '" cwd "' && exec "
                                                   (string/join argv " "))])
              argv))
  (def handle (os/spawn full :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (def err (:read (get handle :err) :all))
  (def code (:wait handle))
  [code (string out (or err ""))])

# ---- argument parsing -----------------------------------------------------

(defn main [& args]
  (def argv (slice args 1))
  (var base "")
  (each arg argv
    (cond
      (= arg "--all") (set base "ALL")
      (string/has-prefix? "--base=") (set base (string/slice arg (length "--base=")))
      nil))

  (unless (> (length base) 0)
    # origin/main, then its merge base with HEAD, then HEAD^. A fresh clone with
    # no remote has neither, and an empty base means "everything".
    (def [ok out] (run ["git" "rev-parse" "--verify" "--quiet" "origin/main"]))
    (when (= ok 0)
      (def [mb-ok mb] (run ["git" "merge-base" "origin/main" "HEAD"]))
      (when (= mb-ok 0) (set base (string/trim mb))))
    (when (= (length base) 0)
      (def [h-ok h] (run ["git" "rev-parse" "--verify" "--quiet" "HEAD^"]))
      (when (= h-ok 0) (set base (string/trim h)))))

  # The changed paths.
  (def changed @[])
  (if (= base "ALL")
    (do
      (def [_ out] (run ["git" "ls-files"]))
      (each line (string/split "\n" out)
        (when (> (length (string/trim line)) 0)
          (array/push changed (string/trim line)))))
    (do
      (def [_ diff-committed] (run ["git" "diff" "--name-only" base]))
      (def [_ diff-cached] (run ["git" "diff" "--name-only" "--cached"]))
      (def [_ untracked] (run ["git" "ls-files" "--others" "--exclude-standard"]))
      (def seen @{})
      (each text [diff-committed diff-cached untracked]
        (each line (string/split "\n" text)
          (def path (string/trim line))
          (when (and (> (length path) 0) (not (get seen path)))
            (put seen path true)
            (array/push changed path))))))

  # Map each path to the checks it reaches. Anything that matches no rule is
  # unknown, which forces the full run.
  (var elm-app false)
  (var docs false)
  (var unknown false)
  (each path changed
    (cond
      (or (string/has-prefix? ".scratch/" path)
          (string/has-suffix? ".log" path))
        nil
      (or (string/has-prefix? "src/" path)
          (string/has-prefix? "app/" path)
          (string/has-prefix? "tests/" path)
          (= path "elm.json")
          (string/has-prefix? "review/" path))
        (set elm-app true)
      (or (string/has-prefix? "docs/" path) (string/has-suffix? ".md" path))
        (set docs true)
      (set unknown true)))

  (when unknown (set elm-app true) (set docs true))

  # ---- results ----------------------------------------------------------
  # Wall clock, sub-second; `os/time` truncates to whole seconds on macOS.
  (def started (os/clock))
  (def failed @[])
  (def passed @[])
  (def skipped @[])

  (defn note [heading]
    # No newline: the verdict lands on the same line, as the shell version did.
    # `flush` is what makes that ordering visible when stdout is a pipe.
    # `printf` appends a newline in Janet; `prin` does not. The padding is what
    # puts the verdict on the same column for every check, which is why the shell
    # version used `printf '  %-52s'` rather than `echo`.
    (prin (string/format "  %-52s" heading)))

  (defn pass [name]
    # `prin`, not `print`: the label was written without a newline so the verdict
    # belongs on the same line, which is what the shell version printed.
    (prin (green "PASS"))
    (print "")
    (array/push passed name))

  (defn flunk [name &opt detail]
    (prin (red "FAIL"))
    (print "")
    (when (and detail (> (length detail) 0))
      (each line (string/split "\n" (string/trim detail))
        (print (string "    " line))))
    (array/push failed name))

  # ---- the Elm checks ---------------------------------------------------
  (if elm-app
    (do
      (note "format")
      (def [code _] (run ["npm" "run" "--silent" "format:check"]))
      (if (= code 0) (pass "format") (flunk "format" "run: npm run format"))

      (note "review (zero findings)")
      (def [rcode _] (run ["npm" "run" "--silent" "review"]))
      (if (= rcode 0) (pass "review") (flunk "review" "run: npm run review"))

      (note "lint ratchet")
      (def [tcode tout] (run ["janet" "scripts/lint-ratchet.janet"]))
      (if (= tcode 0) (pass "ratchet") (flunk "ratchet" tout)))
    (array/concat skipped @["format" "review" "ratchet"]))

  # ---- doc checks -------------------------------------------------------
  (if docs
    (do
      (note "comments, doc pointers, glossary")
      (def [dcode dout] (run ["janet" "scripts/doc-integrity.janet"]))
      (if (= dcode 0) (pass "docs") (flunk "docs" dout)))
    (array/push skipped "doc integrity"))

  # ---- the verdict ------------------------------------------------------
  (def elapsed (- (os/clock) started))
  # Recording never fails a run (ADR 0017).
  (try
    (run ["janet" "scripts/budget.janet" "record" "check"
          (string (math/floor (* 1000 elapsed)))])
    ([_] nil))

  (when (> (length skipped) 0)
    (printf "  skipped: %s\n" (string/join skipped ",")))
  (print "")

  (if (= (length failed) 0)
    (do
      # Janet's `format` has no `%d`; string concatenation is the portable form.
      (print (string "RESULT: PASS (" (length passed) " check(s), "
                     (math/floor elapsed) "s)"))
      (os/exit 0))
    (do
      (printf "RESULT: FAIL (%s)\n" (string/join failed ","))
      (os/exit 1))))