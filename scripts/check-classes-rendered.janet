#!/usr/bin/env janet
# Gate check 11b: every class the app renders has a rule in the shipped CSS.
#
# **Why this is a parser and not a substring search.**
#
# A substring search is what this check used to be in a sibling repo:
# `("." ++ class) not-in css`. It passed a stylesheet that had deleted
# `.border { ... }`, because `.border-t` and `.border-sand` were still present and
# both contain the substring `.border`. A missing base rule shipped green.
#
# That is the failure mode verification-by-conformance exists to avoid: the check
# agreed with the CSS instead of testing it. So this reads the *selector* of every
# rule, unescapes Tailwind's escaping, and compares whole class tokens. The
# parser lives in `css.janet` because check 11d needs the identical definition.
#
# Two directions, both required:
#
#   1. **Rendered -> CSS.** Every class in the built HTML has a rule. This is the
#      user-visible failure: an element styled in markup and not on screen.
#   2. **CSS -> rendered.** Every class in the built CSS is used somewhere. Not a
#      correctness bug, but a bundle defect: it means Tailwind scanned a file it
#      should not have, and the stylesheet carries dead weight.
#
# Direction 1 is the gate. Direction 2 is a budget with a named ceiling rather
# than a hard zero, because a class used only on a state a static build never
# reaches is legitimate — see the note at the ratio below.
#
# Usage:
#     janet scripts/check-classes-rendered.janet [--dist DIR]
#
# Exit codes: 0 every rendered class has a rule, 1 otherwise.

(import ./janet/lib/support :prefix "s/")
(import ./janet/lib/css :prefix "c/")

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

#: Direction 2's ceiling, as a multiple of the rendered set.
#:
#: Every class in the stylesheet traces to the safelist, and the safelist traces
#: to the Elm source. A class that appears in neither the built pages nor a
#: rendered state is still legitimate: the signed-in row and the "View order"
#: link only render on states a static build never reaches, so `flex-row`,
#: `gap-3`, `items-center` and `underline` are all real and all unrendered here.
#:
#: A fixed number would therefore be wrong in both directions: too tight as the
#: app grows, too loose to catch the bug it exists for. That bug — Tailwind
#: scanning the 14,700-line generated catalog — produces a *different order of
#: magnitude*, so the budget is a ratio with generous headroom that names its own
#: measurement when it fails.
(def allowed-ratio 3)

(defn main [& args]
  (def sheets (filter |(and (string/has-prefix? (string "assets/") $)
                             (string/has-suffix? ".css" $))
                      (s/walk dist)))
  (unless (= (length sheets) 1)
    (print (string "FAIL expected exactly one built stylesheet, found "
                   (length sheets)))
    (os/exit 1))

  (def css-body (s/slurp (s/join dist (first sheets))))
  (def in-css (c/css-classes css-body))
  (def rendered (c/rendered-classes dist))

  (when (= (length rendered) 0)
    (print "FAIL no rendered HTML with a class attribute was found")
    (os/exit 1))

  (var missing 0)
  (each name (sort (keys rendered))
    (unless (get in-css name)
      (++ missing)
      (s/fail (string (get rendered name) " renders `" name
                      "` but the stylesheet has no `." name "` rule"))))

  (when (> missing 0)
    (os/exit 1))

  # Direction 2, as a ratio rather than a constant. See `allowed-ratio`.
  (def surplus @[])
  (each name (sort (keys in-css))
    (unless (get rendered name)
      (array/push surplus name)))
  (def ceiling (max 8 (* (length rendered) allowed-ratio)))
  (when (> (length surplus) ceiling)
    (each name (slice surplus 0 (min 20 (length surplus)))
      (s/fail (string "stylesheet has `." name "`, which no built page renders")))
    (s/fail (string (length surplus) " unrendered classes exceed the budget of "
                    ceiling " (" allowed-ratio "x the " (length rendered)
                    " rendered) — Tailwind is scanning beyond the safelist"))
    (os/exit 1))

  (s/finish (string (length rendered) " rendered class(es), each with an exact rule; "
                    (length surplus) " safelisted-but-unrendered (budget " ceiling ")")))
