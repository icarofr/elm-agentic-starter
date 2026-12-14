#!/usr/bin/env janet
# Check 11d: the stylesheet is exactly the safelist, and stays small.
#
# **The hole 11b cannot see.** Check 11b proves `rendered ⊆ stylesheet`: every
# class the built HTML carries has a rule. It says nothing about the other
# direction, and the other direction is where the over-ship lived. A stylesheet
# that defines every rendered class *and* 2,000 classes nothing can name passes
# it immediately — which is exactly what a bare `@import "tailwindcss"` produces,
# by compiling `.elm-tailwind/Tailwind.elm`'s 14,700 generated lines into rules.
#
# Measured on the sibling project this check came from: 185,829 bytes and 2,286
# rules to style 229 rendered classes, with 11b green the whole time.
#
# The invariant is **set equality**, not a size heuristic, because equality fails
# in both directions and names which one broke:
#
#   * **over-ship** — a rule whose class the safelist lacks is a rule no Elm code
#     can name. Under `source(none)` this is empty by construction; if it is not,
#     the source list widened again (a bare import, a stray `@source`, a plugin
#     that re-enables scanning).
#   * **under-ship** — a safelist class with no rule is a class the app names and
#     Tailwind refused. Check 11b only knows classes that reached *this* build's
#     HTML; a token used on one route, behind a `case`, or in a component the
#     build never renders is invisible to it and visible here.
#
# The byte ceilings are the blunt guard, kept because they are the only one that
# still works if the safelist itself grows. They are a *cliff far above today's
# value*, not a target: a budget that must be hit is a budget met by emitting less.
#
# Usage:
#     janet scripts/check-css-exact.janet [--dist DIR]
#
# Exit codes: 0 exact and within budget, 1 otherwise.

(import ./janet/lib/support :prefix "s/")
(import ./janet/lib/css :prefix "c/")

#: Uncompressed ceiling. Today: ~8 KB for ~35 classes. The over-ship this check
#: exists to catch measured 175,000 bytes in this repo, so a return of it cannot
#: pass while ordinary token growth can.
(def MAX-BYTES (* 24 1024))

#: Compressed ceiling, because that is what a visitor downloads.
(def MAX-GZIP-BYTES (* 8 1024))

#: The extractor's output, written by `elm-tailwind-classes` on every build.
(def safelist-path ".elm-tailwind/safelist.txt")

(defn- arg-value [flag fallback]
  (var found fallback)
  (var i 0)
  (def argv (dyn :args))
  (while (< i (length argv))
    (when (= (get argv i) flag)
      (set found (get argv (+ i 1))))
    (++ i))
  found)

(def dist (arg-value "--dist" "dist"))

# ---- gzip, so the compressed ceiling measures what a visitor downloads -------

(defn gzip-size
  "Bytes of `text` compressed at level 9.

  Janet has no gzip in core and a C extension would be one more build step on
  every CI runner, so this pipes through the platform's `gzip`. It fails closed
  on a missing compressor rather than silently skipping the ceiling: a size limit
  that disappears when a tool is absent is not a limit."
  [text]
  (def handle (os/spawn ["gzip" "-9" "-c"] :p {:in :pipe :out :pipe}))
  (def in (get handle :in))
  (def out (get handle :out))
  # ~64 KB is larger than a pipe buffer, so writing the whole stylesheet before
  # reading would deadlock once it grows past that. Write in bounded chunks.
  (var offset 0)
  (def total (length text))
  (while (< offset total)
    (def chunk (string/slice text offset (min total (+ offset 65536))))
    (:write in chunk)
    (set offset (+ offset (length chunk))))
  (:close in)
  (def compressed (:read out :all))
  (:wait handle)
  (length compressed))

(defn main [& args]
  (unless (s/exists? safelist-path)
    # Fail-closed. An absent safelist means the extractor did not run, and a
    # comparison against an empty set would "pass" by proving nothing.
    (print (string "FAIL no " safelist-path
                   " — run `npm run build` first (the check proved nothing)"))
    (os/exit 1))

  (def safelist @{})
  (each word (string/split " " (s/slurp safelist-path))
    (when (> (length word) 0) (put safelist word true)))
  (when (= (length safelist) 0)
    (print (string "FAIL " safelist-path " is empty — the extractor emitted nothing"))
    (os/exit 1))

  (def paths
    (sort (filter |(and (string/has-prefix? "assets/" $)
                         (string/has-suffix? ".css" $))
                  (s/walk dist))
          |(> (or (os/stat (s/join dist $1) :size) 0)
              (or (os/stat (s/join dist $2) :size) 0))))
  (when (= (length paths) 0)
    (print (string "FAIL no stylesheet under " dist "/assets/ — the build emitted none"))
    (os/exit 1))

  (def defined @{})
  (each path paths
    # `each` over a table iterates *values*; `eachp` gives key/value pairs. Using
    # `each` here keyed the set on `true` and made every safelist class look
    # under-shipped.
    (eachp [cls _] (c/css-classes (s/slurp (s/join dist path)))
      (put defined cls true)))

  (when (= (length defined) 0)
    (print (string "FAIL no class selectors parsed from " (length paths)
                   " stylesheet(s) — the check proved nothing"))
    (os/exit 1))

  (var raw 0)
  (each path paths (set raw (+ raw (or (os/stat (s/join dist path) :size) 0))))
  (var compressed 0)
  (each path paths
    (set compressed (+ compressed (gzip-size (s/slurp (s/join dist path))))))

  (var problems 0)
  (defn problem [msg] (++ problems) (print (string "FAIL " msg)))

  (def over (sort (filter |(not (get safelist $)) (keys defined))))
  (when (> (length over) 0)
    (problem (string (length over) " rule(s) are emitted for classes the safelist "
                     "does not contain — the stylesheet is scanning a source it "
                     "should not"))
    (each cls (slice over 0 (min 15 (length over)))
      (print (string "     over-shipped: " cls)))
    (when (> (length over) 15)
      (print (string "     … and " (- (length over) 15) " more"))))

  (def under (sort (filter |(not (get defined $)) (keys safelist))))
  (when (> (length under) 0)
    (problem (string (length under) " safelist class(es) produced no rule — the app "
                     "names them and Tailwind refused them, so they style nothing"))
    (each cls (slice under 0 (min 15 (length under)))
      (print (string "     under-shipped: " cls)))
    (when (> (length under) 15)
      (print (string "     … and " (- (length under) 15) " more"))))

  (when (> raw MAX-BYTES)
    (problem (string "the stylesheet is " (s/group-digits raw) " bytes, over the "
                     (s/group-digits MAX-BYTES)
                     " ceiling — this is the size of the over-ship bug")))
  (when (> compressed MAX-GZIP-BYTES)
    (problem (string "the gzipped stylesheet is " (s/group-digits compressed)
                     " bytes, over the " (s/group-digits MAX-GZIP-BYTES)
                     " ceiling")))

  (when (> problems 0)
    (os/exit 1))

  (s/finish (string "the stylesheet is exactly the safelist (" (length defined)
                    " classes, " (s/group-digits raw) " bytes, "
                    (s/group-digits compressed) " gzipped of "
                    (s/group-digits MAX-BYTES) "/" (s/group-digits MAX-GZIP-BYTES) ")")))
