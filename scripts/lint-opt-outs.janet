#!/usr/bin/env janet
# The lint opt-outs guard.
#
# `docs/lint-opt-outs.md` is the record of every rule this repo silences. This
# script is what makes that record true: it reads `ReviewConfig.ignoredDirectories`
# and fails in BOTH directions.
#
#   * a directory the config ignores, with no row in the doc: a silent exemption
#   * a row in the doc naming a directory the config does not ignore: a stale
#     reason, which is worse than none because it looks considered
#
# Same two-direction discipline as the comment allowlist (check 13): one direction
# rots silently, both directions do not.
#
# Usage:
#     janet scripts/lint-opt-outs.janet
#
# Exit codes: 0 the doc and the config agree, 1 otherwise.

(import ./janet/lib/support :prefix "s/")

(def CONFIG "review/src/ReviewConfig.elm")
(def DOC "docs/lint-opt-outs.md")

(def ignored-block
  # `[` ... `]` of a list literal.
  (peg/compile ~(* (any (set " \t\r\n"))
                   "[" (capture (any (if-not "]" 1))) "]")))

(defn quoted-strings
  "Every `\"...\"` literal in `text`, in order. A code walk rather than a peg:
  a peg matches only at the index given, so it would need an explicit cursor
  anyway, and a loop says that more plainly than a possessive `(any ...)`."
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

(defn ignored-directories
  "The directories `ReviewConfig.ignoredDirectories` names, or nil when the
  declaration cannot be found.

  **Anchored in code, not in the grammar.** A Janet peg matches only at the index
  it is given, so a grammar beginning `ignoredDirectories` looks for that literal
  at byte 0 and finds nothing in a real module. Finding the assignment first and
  matching the list literal from there is the shape that works."
  []
  (def source (s/slurp-maybe CONFIG))
  (unless source (error (string CONFIG " is missing")))
  (def at (string/find "ignoredDirectories =" source))
  (unless at nil)
  # `(+ at 1)` lands one byte *inside* the literal, where neither `[` nor
  # whitespace can match, so the capture was always nil. The offset has to be
  # the match length.
  (def body (first (peg/match ignored-block source
                              (+ at (length "ignoredDirectories =")))))
  (unless body nil)
  (quoted-strings body))

(defn documented
  "The directories the `## Ignored directories` table explains.

  Scoped to that section on purpose: the \"considered and rejected\" table also
  has backticked rows, but those are rule names, not paths, and conflating the
  two makes the guard report a stale path for a rejected rule."
  []
  (def body (s/slurp-maybe DOC))
  (unless body (error (string DOC " is missing")))
  (def rows @{})
  (var in-section false)
  (each line (string/split "\n" body)
    (cond
      (= line "## Ignored directories") (set in-section true)
      (and in-section (string/has-prefix? "## " line)) (set in-section false)
      in-section
        (when (string/has-prefix? "|" line)
          (def cells (string/split "|" line))
          # `| \`dir\` | why |` splits to ["", " `dir` ", " why ", ""].
          (def first-cell (if (> (length cells) 1)
                            (string/trim (get cells 1))
                            ""))
          # The whole cell must be exactly one backticked name. Checking the
          # capture against the cell itself compared `src/Api` with `` `src/Api` ``
          # and matched nothing — so every documented directory looked absent and
          # the guard failed a correct repo.
          (when (and (string/has-prefix? "`" first-cell)
                     (string/has-suffix? "`" first-cell)
                     (> (length first-cell) 2))
            (def inner (string/slice first-cell 1 (- (length first-cell) 1)))
            (unless (string/find "`" inner)
              (put rows inner true))))
      nil))
  rows)

(defn main [& args]
  (each path [CONFIG DOC]
    (unless (s/exists? path)
      (print "FAIL " path " is missing")
      (os/exit 1)))

  (def ignored (try (ignored-directories)
                    ([err] (do (print "FAIL could not parse ignoredDirectories from "
                                      CONFIG " (" err ")")
                               (os/exit 1)))))
  (def rows (documented))

  (var problems 0)
  (defn problem [msg] (++ problems) (print "FAIL " msg))

  (each directory ignored
    (unless (get rows directory)
      (problem (string CONFIG " ignores " directory ", but " DOC
                       " has no row explaining why"))))

  (each directory (sort (keys rows))
    (unless (s/in-set? directory ignored)
      (problem (string DOC " explains " directory ", but " CONFIG
                       " does not ignore it — the reason is stale"))))

  (when (> problems 0)
    (os/exit 1))

  (print (string "OK " (length ignored) " ignored "
                 (if (= (length ignored) 1) "directory" "directories")
                 ", each with a reason")))
