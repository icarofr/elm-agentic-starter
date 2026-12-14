#!/usr/bin/env janet
# Strip comments from Elm modules, preserving module documentation's `@docs`.
#
# Deletion is the whole point of ADR 0014, so this is intentionally blunt: a
# `{-| ... -}` block keeps only its `@docs` line (Elm requires it to expose a
# module's values), and every other comment goes.
#
# Usage:
#     janet scripts/strip-comments.janet FILE.elm [FILE.elm ...]
#     janet scripts/strip-comments.janet --check FILE.elm   # report only
#
# Exit codes: always 0. This is a formatter, not a check.

(import ./janet/lib/support :prefix "s/")

(defn indentation
  "The leading whitespace of `line`."
  [line]
  (string/slice line 0 (- (length line) (length (string/triml line)))))

(defn strip [lines]
  (def out @[])
  (var i 0)
  (def n (length lines))
  (while (< i n)
    (def line (get lines i))
    (def stripped (string/triml line))
    (cond
      # Module or declaration documentation: keep only `@docs`, which Elm
      # requires to expose a module's values.
      (string/has-prefix? "{-|" stripped)
        (do
          (def block @[line])
          (while (and (not (string/find "-}" (last block))) (< (+ i 1) n))
            (++ i)
            (array/push block (get lines i)))
          (def docs (filter |(string/has-prefix? "@docs" (string/trim $)) block))
          (when (> (length docs) 0)
            (def body (string/join (map string/trim docs) " "))
            (array/push out (string (indentation line) "{-| " body " -}\n")))
          (++ i))

      (string/has-prefix? "{-" stripped)
        (do
          (while (and (not (string/find "-}" (get lines i))) (< (+ i 1) n))
            (++ i))
          (++ i))

      (string/has-prefix? "--" stripped)
        (++ i)

      # A trailing comment on a code line is left alone: it is rare here, and
      # removing it risks mangling a string literal containing "--".
      (do (array/push out line) (++ i))))
  out)

(defn collapse-blank-runs [lines]
  (def out @[])
  (each line lines
    (unless (and (= "" (string/trim line))
                 (> (length out) 0)
                 (= "" (string/trim (last out))))
      (array/push out line)))
  out)

(defn comment-lines [lines]
  (length (filter |(or (string/has-prefix? "{-" (string/trim $))
                       (string/has-prefix? "--" (string/trim $)))
                 lines)))

(defn main [& args]
  # `args` is `(script-path flag ...)`; the flags start at index 1.
  (def argv (slice args 1))
  (def check-only (s/in-set? "--check" argv))
  (def paths (filter |(not (string/has-prefix? "--" $)) argv))
  (each path paths
    (def original (s/slurp path))
    (def before (comment-lines (string/split "\n" original)))
    (def new (string/join (collapse-blank-runs (strip (string/split "\n" original))) "\n"))
    (def after (comment-lines (string/split "\n" new)))
    (if check-only
      (print (string path ": " before " -> " after " comment lines"))
      (do
        (with [handle (file/open path :w)] (file/write handle new))
        (print (string path ": removed " (- before after) " (left " after ")")))))
  0)
