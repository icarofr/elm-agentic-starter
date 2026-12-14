#!/usr/bin/env janet
# Check 11: which stylesheets this repo may contain, and whether the one is real.
#
# The thesis is that styling is named in Elm. `Factory.NoRawStyle` enforces the
# Elm half, and it cannot see a `.css` file at all — so the filesystem half lives
# here.
#
# **Why the question is not "is the count zero".** It used to be, when elm-css
# could express `@font-face` in Elm. Tailwind v4 changes that: `@theme` registers
# a design token with Tailwind's engine and `@font-face` has no utility form, so
# a webfont policy with `size-adjust` and `ascent-override` *requires* a
# stylesheet. The check therefore sharpens instead of loosening, to five
# questions:
#
#   1. Is there exactly one hand-written stylesheet, and is it the named one?
#   2. Does it declare `@import "tailwindcss"` — i.e. is it the Tailwind entry
#      point, or a stylesheet that merely escaped the count?
#   3. Does that import carry `source(none)`? Without it Tailwind scans the tree
#      and compiles `.elm-tailwind/Tailwind.elm` — 14,700 lines of utility names
#      — into the bundle. Measured here: 175 KB and 2,058 rules to style 30
#      classes. Check 11d proves the *result*; this proves the *cause* is still
#      absent, so a regression names the line to fix rather than only the size it
#      produced.
#   4. Does `index.js` import it? A file that exists and is never imported is the
#      injected `<link>` failure with no `<link>` to catch.
#   5. Is every other `.css` on disk either generated output declared in
#      `review/rendered-types.json`, or absent?
#
# Question 3 is the sharpening: without it the check is satisfiable by deleting
# the stylesheet, and with only 1 and 2 it is satisfiable by keeping it and
# breaking it.
#
# Usage:
#     janet scripts/check-css.janet
#
# Exit codes: 0 exactly one real entry point, 1 otherwise.

(import ./janet/lib/support :prefix "s/")
(import ./janet/lib/json :prefix "j/")

# The one stylesheet this repo may author, relative to the repo root.
(def allowed @["app/style.css"])

# The file that must import it into the client bundle.
(def entry "index.js")

# The framework config that must not inject a `<link>`.
(def config "elm-pages.config.mjs")

# Generated directory names, wherever they appear. `generatedOutput` names them
# relative to the repo root (`.elm-tailwind`), but `elm-tailwind-classes gen`
# writes the same tree into `canary/.elm-tailwind/`, so a root-relative compare
# alone treats the canary's copy as hand-written CSS. The name is the invariant;
# the parent directory is not.
(def generated-names @{".elm-tailwind" true "elm-stuff" true ".elm-pages" true
                       "dist" true "gen" true})

# `|` alternation rather than `(?i)`: Janet's PEG has no inline flags, and these
# patterns are only ever matched against this repo's own files.
(def tailwind-import
  (peg/compile ~(* "@import" (some " ") (set "\"'") "tailwindcss" (set "\"'"))))

(def source-none
  (peg/compile ~(* "@import" (some " ") (set "\"'") "tailwindcss" (set "\"'")
                   (some " ") "source(none)")))

(def css-import
  (peg/compile ~(* "import" (some " ") (set "\"'") (capture (some (+ (if-not (set "\"'") 1))))
                   (set "\"'"))))

(def stylesheet-link
  (peg/compile ~(* "rel=" (any " ") (set "\"'") "stylesheet" (set "\"'"))))

(defn declared-generated []
  # Generated directories, from the same declaration check 5 reads. A second list
  # of generated paths would drift from the first, and the two checks would
  # disagree about what "generated" means — which is how a generated file becomes
  # an unread one.
  (def text (s/slurp-maybe "review/rendered-types.json"))
  (unless text
    (error "could not read review/rendered-types.json"))
  (def declaration (try (j/decode text) ([err] (error (string "could not parse review/rendered-types.json: " err)))))
  (def entries (get declaration "generatedOutput"))
  (unless entries
    (error "review/rendered-types.json declares no generatedOutput"))
  (map |(string/trim $ "/") entries))

(defn path-segments [rel]
  (string/split "/" rel))

(defn is-generated [generated rel]
  (def segments (path-segments rel))
  (def parents (slice segments 0 (- (length segments) 1)))
  (or
    (find |(in generated-names $) parents)
    (find |(or (= rel $) (string/has-prefix? (string $ "/") rel)) generated)))

(defn main [& args]
  (def generated (declared-generated))

  # Every `.css` the walker sees, minus the generated trees.
  (def css-files
    (filter |(not (is-generated generated $)) (s/glob-suffix "." ".css")))

  (def found (filter |(s/in-set? $ allowed) css-files))

  # 1 and 5: a hand-written stylesheet that is not the named one.
  (each rel css-files
    (unless (s/in-set? rel allowed)
      (s/fail (string "hand-written stylesheet " rel
                      " — the only CSS this repo may contain is "
                      (string/join allowed ", ")
                      " (declared generated output excepted)"))))

  # 2 and 3: the declared one exists and is the Tailwind entry point.
  (each rel allowed
    (unless (s/in-set? rel found)
      (s/fail (string rel " is the declared Tailwind entry point but does not exist — "
                       "the stylesheet the client bundle imports is missing"))))

  (each rel found
    (def body (s/slurp-maybe rel))
    (cond
      (not body)
        (s/fail (string rel " could not be read"))

      (not (peg/find tailwind-import body))
        (s/fail (string rel " is the declared Tailwind entry but contains no "
                          "@import \"tailwindcss\" — it is a stylesheet, not the "
                          "entry point"))

      (not (peg/find source-none body))
        (s/fail (string rel " imports \"tailwindcss\" without source(none) — Tailwind "
                          "then scans the tree, and .elm-tailwind/Tailwind.elm is "
                          "14,700 lines of utility names, so the stylesheet ships rules "
                          "no page can use (175 KB to serve 8 KB; check 11d measures "
                          "the result)"))
      nil))

  # 4: `index.js` imports it. A file nothing imports is not part of the bundle.
  (def entry-body (s/slurp-maybe entry))
  # `import "./app/style.css"` in the client entry. The capture is the path; the
  # match is anchored on `import` so a string elsewhere in the file cannot
  # satisfy it.
  # Every `import "...."` specifier in the entry, filtered to CSS.
  #
  # This scans occurrences in code rather than in one peg. A single peg cannot
  # do it: `(any (if-not "import" 1))` is **possessive**, so it stops at the
  # first `import` in the file — here `import userInit from "/index"` — and the
  # quote rule then fails with no option to resume at the *next* `import`. The
  # grammar silently matched nothing, every stylesheet looked unimported, and
  # the check failed a correct repo. Advancing past each occurrence is the
  # behaviour the possessive rule cannot express.
  (def import-specs
    (if entry-body
      (do
        (def specs @[])
        (var from 0)
        (while true
          (def at (string/find "import" entry-body from))
          (if (not at) (break))
          (set from (+ at 6))
          (def after (string/slice entry-body (+ at 6)))
          (def trimmed (string/triml after))
          (def skipped (- (length after) (length trimmed)))
          (when (and (> skipped 0) (> (length trimmed) 0)
                     (find |(= $ (string/slice trimmed 0 1)) ["\"" "'"]))
            (def quote (string/slice trimmed 0 1))
            (def close (string/find quote (string/slice trimmed 1)))
            (when close
              (array/push specs (string/slice trimmed 1 (+ close 1))))))
        specs)
      @[]))
  (def entry-imports
    (filter |(string/has-suffix? ".css" $) import-specs))

  (each rel found
    (def base (last (path-segments rel)))
    (def imported
      (find (fn [candidate]
              (def clean (string/replace-all "./" "" candidate))
              (or (= clean rel) (string/has-suffix? base clean)))
            entry-imports))
    (unless imported
      (s/fail (string entry " does not import " rel
                      " — Tailwind's CSS never reaches the bundle, so HMR and the "
                      "production stylesheet both stop working"))))

  # The framework config must not inject a `<link>` either: that is the same
  # bypass by a different route.
  (def config-body (s/slurp-maybe config))
  (when config-body
    (eachp [index line] (string/split "\n" config-body)
      (when (and (peg/find stylesheet-link line)
                 (not (string/has-prefix? "//" (string/triml line))))
        (s/fail (string config ":" (inc index) " injects a stylesheet <link>")))))

  (s/finish (string "exactly one hand-written stylesheet ("
                    (string/join allowed ", ")
                    ") declares @import \"tailwindcss\" source(none), is imported by "
                    entry ", and no stylesheet is injected")))
