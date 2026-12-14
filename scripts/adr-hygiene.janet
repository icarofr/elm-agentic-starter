#!/usr/bin/env janet
# ADR hygiene: numbering is unique, gapless, and indexed.
#
# Cookout needs an `adr-numbers` CI job because two pull requests whose checks ran
# side by side can both take the same number. This repo has the same risk and no
# check, and the index is a second place to drift.
#
# Three rules, all cheap:
#
#   1. Every `docs/adr/NNNN-*.md` has a number that is 4 digits and unique.
#   2. Numbers are consecutive from 0001. A gap means a file was deleted or
#      renumbered; either is a lost record, since an ADR is append-only.
#   3. `docs/adr/README.md` has exactly one row per ADR, and its link resolves.
#
# Usage:
#     janet scripts/adr-hygiene.janet
#
# Exit codes: 0 clean, 1 on any violation.

(import ./janet/lib/support :prefix "s/")

(def DIRECTORY "docs/adr")
(def INDEX "docs/adr/README.md")

(def adr-name
  # `NNNN-kebab-case.md`, exactly. `-1` is "end of input" and adds no capture of
  # its own, but `(some ...)` here is bare, not captured, so the only capture is
  # the number — a grammar with two captures would return them as a tuple and
  # break the caller that expects one string.
  (peg/compile ~(* (capture (between 4 4 (range "09")))
                   "-" (some (+ (range "az") (range "09") "-")) ".md" -1)))

(def index-link
  # `](NNNN-name.md)`
  (peg/compile ~(* "](" (capture (* (between 4 4 (range "09"))
                                    "-" (some (+ (range "az") (range "09") "-"))
                                    ".md")) ")")))

(def rewrite-marker
  # `Rewritten on YYYY-MM-DD, because ` at the start of a line — the declared
  # revision that makes an edit to an existing ADR legal.
  (peg/compile ~(* :d "Rewritten on " (between 4 4 (range "09")) "-"
                   (between 2 2 (range "09")) "-" (between 2 2 (range "09"))
                   ", because ")))

(defn find-all
  "Every capture of `grammar` in `text`, scanning forward past each match. A peg
  that begins with a literal only matches at the index given, so this loop is
  what makes a find-all behaviour.

  **Advance one byte on failure.** Breaking on the first non-match treats an
  anchored grammar as a document-wide search and finds nothing: the peg tried at
  index 0 is looking for `](` where the document starts with `| `."
  [grammar text]
  (def out @[])
  (var from 0)
  (while (< from (length text))
    (def m (peg/match grammar text from))
    (if m
      (do
        (array/push out (first m))
        # **One byte, not the capture length.** The capture is the filename, but
        # the match is `](filename)`; advancing by the capture lands *inside* the
        # matched text, where the scan can rematch a fragment and invent a name.
        (++ from))
      (++ from)))
  out)

(defn adr-files
  "The ADR markdown filenames, sorted. README is the index, not an ADR."
  []
  (if (not (os/stat DIRECTORY))
    @[]
    (sort (filter |(and (string/has-suffix? ".md" $) (not= $ "README.md"))
                  (os/dir DIRECTORY)))))

(defn git
  "Run a git command and return [exit-code stdout]. `:out` is captured, `:err`
  discarded, so a failing git call is a nil answer rather than a crash."
  [argv]
  (def handle (os/spawn (array/concat @["git"] argv) :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (def code (:wait handle))
  [code (or out "")])

(defn diff-name-status
  "Paths whose diff status is `M` (modified) against HEAD."
  []
  (def [code out] (git ["diff" "--name-status" "HEAD"]))
  (if (not= code 0)
    @[]
    (do
      (def modified @[])
      (each line (string/split "\n" out)
        (def parts (string/split "\t" line))
        (when (and (>= (length parts) 2) (= (get parts 0) "M"))
          (array/push modified (get parts 1))))
      modified)))

(defn removed-lines
  "The non-blank lines `path` removes relative to HEAD."
  [path]
  (def [code out] (git ["diff" "--unified=0" "HEAD" "--" path]))
  (if (not= code 0)
    @[]
    (filter |(and (string/has-prefix? "-" $)
                  (not (string/has-prefix? "---" $))
                  (> (length (string/trim (string/slice $ 1))) 0))
            (string/split "\n" out))))

(defn append-only
  "An ADR may be rewritten, but a rewrite must be *declared*.

  The previous rule was absolute: an ADR could only gain lines, and any edit to
  an existing line failed. That protected the record and it also preserved
  falsehoods. When the styling substrate moved from elm-ui to Tailwind, ADR 0006
  described a decision the repo no longer made; an additive \"superseded by\" line
  would have left a page of confident, wrong prose above it, which a reader
  skimming for the decision reads first.

  This repo is a skeleton copied into every future project, so a stale ADR is
  copied too. The rule therefore distinguishes two edits:

  - **A correction or rewrite** — the ADR keeps its number and its decision, and
    its body is brought back into agreement with the code. Allowed, and the header
    must say so: `Rewritten on YYYY-MM-DD, because <reason>.` The date and the
    reason are what a future reader needs to know the record was revised rather
    than written that way.
  - **A silent edit** — lines removed with no rewrite note. Fails. This is the
    case that erases history, and it is still the case this check exists for.

  A deleted ADR is still a lost record: the numbering-gap rule fails it, so
  removal is not an escape."
  [problems]
  (each path (diff-name-status)
    (when (and (string/has-prefix? "docs/adr/" path)
               (string/has-suffix? ".md" path)
               (not= path "docs/adr/README.md"))
      (def removed (removed-lines path))
      (when (> (length removed) 0)
        # A declared rewrite is allowed. The marker is deliberately prose in the
        # ADR's own header rather than a machine-readable tag, because the reader
        # it protects is a human or an agent skimming the decision.
        (def body (or (s/slurp-maybe path) ""))
        (unless (peg/find rewrite-marker body)
          (array/push problems
                      (string path " edits an existing ADR (removes "
                              (length removed) " line(s)) without declaring it; "
                              "add 'Rewritten on YYYY-MM-DD, because <reason>.' to "
                              "the header, or write a new ADR and append a "
                              "'Superseded by' line")))))))

(defn main [& args]
  (def problems @[])
  (def files (adr-files))

  (if (= (length files) 0)
    (do
      (print "FAIL docs/adr has no ADR files")
      (os/exit 1)))

  (def seen @{})
  (each name files
    # Janet has no `continue`: the loop body ends after the `if`, so the "skip"
    # branch must simply not run the rest. A `when` around it is the idiom.
    (def number (first (peg/match adr-name name)))
    (if (not number)
      (array/push problems (string name " is not NNNN-kebab-case.md"))
      (if (get seen number)
        (array/push problems (string name " and " (get seen number) " both claim " number))
        (put seen number name))))

  # Consecutive from 0001: a gap is a deleted or renumbered record.
  (when (> (length seen) 0)
    (def numbers (sort (map scan-number (keys seen))))
    (var index 1)
    (var stopped false)
    (each actual numbers
      (unless stopped
        (when (not= actual index)
          (array/push problems
                      (string "ADR numbers jump: " (string/format "%04d" index)
                              " is missing (next is " (string/format "%04d" actual) ")"))
          (set stopped true))
        (++ index))))

  # The index has one row per ADR, and no row for a file that does not exist.
  (def body (s/slurp-maybe INDEX))
  (if (not body)
    (array/push problems (string INDEX " is missing"))
    (do
      (def linked @{})
      (each one (find-all index-link body)
        (put linked one true))

      (each name files
        (unless (get linked name)
          (array/push problems (string INDEX " has no row for " name))))

      (each name (sort (keys linked))
        (unless (os/stat (string DIRECTORY "/" name))
          (array/push problems (string INDEX " links to " name ", which does not exist"))))

      # A duplicate row means two people edited the table and neither noticed.
      (each name files
        (def needle (string "](" name ")"))
        (var appearances 0)
        (var from 0)
        (while true
          (def at (string/find needle body from))
          (if (not at) (break))
          (++ appearances)
          (set from (+ at 1)))
        (when (> appearances 1)
          (array/push problems (string INDEX " names " name " " appearances " times"))))))

  (append-only problems)

  (when (> (length problems) 0)
    (each problem problems (print (string "FAIL " problem)))
    (os/exit 1))

  (print (string "OK " (length files) " ADRs, numbered 0001-"
                 (string/format "%04d" (length files))
                 ", each with one index row")))