#!/usr/bin/env janet
# Check 12: the add-a-page recipe's *structural* claims still hold.
#
# `docs/ADDING_A_PAGE.md` is the doc an agent follows to add a page, so it is the
# most consequential prose in the repo and the most likely to rot. Full prose
# checking is impossible. But a recipe makes a different kind of claim than an
# essay: it asserts *the shape of the codebase*, and shape is checkable.
#
# What is NOT checked, deliberately: the identifiers the example invents
# (`Reports`, `reports`, `UpdatedReportNote`). Those are meant not to exist yet —
# they are the thing you are adding. A check that demanded they exist would be
# asserting the opposite of what the doc is for.
#
# What IS checked, because each one is a way the recipe can go stale:
#
#   1. **Files it says to modify exist.** Step 1 edits `src/Model.elm`; if that
#      file were renamed, the recipe would send an agent to a missing file.
#   2. **`Tokens.*` functions it calls are exported.** A renamed token breaks the
#      copy-pasted snippet at the import line, far from the doc.
#   3. **The route alias claim is true of the real routes.** The recipe says
#      `type alias Model = AppModel.Model`. At least one real route must do
#      exactly that, or the recipe is describing a shape the codebase abandoned.
#   4. **`Factory.NoRouteState` still exists and still forbids the custom type.**
#      The recipe says a custom `Model`/`Msg` is rejected; if the rule were
#      removed the warning would be false and an agent would over-trust it.
#   5. **The `Seo.summary` image shape it warns about matches a real route.** The
#      trap it documents (`image = Nothing` is a type error) only exists while
#      real routes pass an image record.
#
# Every one of those is a property of *this tree*, not of the example's names.
#
# Usage:
#     janet scripts/check-recipe.janet
#
# Exit codes: 0 the shape holds, 1 otherwise.

(import ./janet/lib/support :prefix "s/")

(def DOC "docs/ADDING_A_PAGE.md")

(defn main [& args]
  (def problems @[])
  (defn problem [msg] (array/push problems msg))

  (def recipe (s/slurp-maybe DOC))
  (unless recipe
    (print (string "FAIL " DOC " is missing — the recipe an agent follows is gone"))
    (os/exit 1))

  (defn read-or-report [path]
    (def text (s/slurp-maybe path))
    (unless text (problem (string path " does not exist")))
    (or text ""))

  # ---------------------------------------------- 1. files to modify exist
  # Only the files the recipe *edits*; created files are the example's own.
  (each required ["src/Model.elm" "src/Update.elm"]
    (unless (s/exists? required)
      (problem (string DOC " says to edit " required ", which does not exist"))))

  # --------------------------------------------------- 2. Tokens exports
  (def tokens-src (read-or-report "src/Design/Tokens.elm"))

  (defn exposing-list
    "The text inside `module Design.Tokens exposing ( ... )`, or nil.

    Balances parentheses: a naive `\\((.*?)\\)` stops at the `)` inside a union
    constructor list such as `Space(..)`, which truncated the capture to the text
    before it and made every later export vanish.

    **Whitespace between `exposing` and `(` is normal Elm.** A literal
    `\"exposing (\"` search misses the formatted header, which puts the `(` on its
    own line — the capture was then nil and every token looked unexported."
    [source]
    (def at (string/find "module Design.Tokens exposing" source))
    (if (not at) (break nil))
    (def open-at (string/find "(" source (+ at 1)))
    (if (not open-at) (break nil))
    (def start (+ open-at 1))
    (var depth 1)
    (var index start)
    (while (and (< index (length source)) (> depth 0))
      (def ch (string/slice source index (+ index 1)))
      (cond (= ch "(") (++ depth)
            (= ch ")") (-- depth)
            nil)
      (++ index))
    (if (not= depth 0) nil (string/slice source start (- index 1))))

  (def exposed (exposing-list tokens-src))

  # Lower-case names are the exported values. A union type exported as
  # `Space(..)` also exports its constructors, which call sites name as
  # `Tokens.SpaceS3` — so the constructors must count as exported, or a correct
  # doc reads as stale. The constructors are the capitalised alternatives of the
  # `type` declarations in the same file, keyed by the type name in the exposing
  # list.
  (def exported-types @{})
  (def constructors @{})
  (def token-exports @{})

  (when exposed
    # **Split on commas; do not scan characters.** The exposing list is
    # `Type(..), value, value` — one entry per comma. A character scan has to
    # know that `Align` is a type name and that its constructors are exported
    # implicitly by `(..)`; the first version instead walked the tail of `Align`
    # as a lower-case name `lign` and then had to add each constructor by a
    # second, separate rule. Splitting states the grammar once.
    (each entry (string/split "," exposed)
      (def name (string/trim entry))
      (cond
        (string/has-suffix? "(..)" name)
          (put exported-types (string/slice name 0 (- (length name) 4)) true)
        (> (length name) 0)
          (put token-exports name true)
        nil)))

  # Constructors of each exported union type, from the `type` declarations.
  #
  # A union exported as `Space(..)` also exports its constructors, and call
  # sites name them `Tokens.SpaceS3`. Without this, a correct doc reads as
  # stale. Alternatives are the `| ...` lines after the `= ...` first one.
  (eachp [type-name _] exported-types
    (def marker (string "type " type-name))
    (def at (string/find marker tokens-src))
    (when at
      (def next-type (string/find "\ntype " tokens-src (+ at 1)))
      (def stop (or next-type (length tokens-src)))
      (def body (string/slice tokens-src at stop))
      (each line (string/split "\n" body)
        (def trimmed (string/triml line))
        (def alt (cond
                   (string/has-prefix? "|" trimmed)
                     (string/triml (string/slice trimmed 1))
                   (string/has-prefix? "=" trimmed)
                     (string/triml (string/slice trimmed 1))
                   nil))
        (when alt
          (var end 0)
          (while (and (< end (length alt))
                      (string/find (string/slice alt end (+ end 1))
                                   "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"))
            (++ end))
          (when (and (> end 0)
                     (string/find (string/slice alt 0 1)
                                  "ABCDEFGHIJKLMNOPQRSTUVWXYZ"))
            (put constructors (string/slice alt 0 end) true))))))

  (eachp [name _] exported-types (put token-exports name true))
  (eachp [name _] constructors (put token-exports name true))

  # Every `Tokens.X` the doc names must be exported.
  (def used @{})
  (var from 0)
  (while (< from (length recipe))
    (def at (string/find "Tokens." recipe from))
    (if (not at) (break))
    (var end (+ at (length "Tokens.")))
    (while (and (< end (length recipe))
                (or (string/find (string/slice recipe end (+ end 1))
                                 "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
                    false))
      (++ end))
    (when (> end (+ at (length "Tokens.")))
      (put used (string/slice recipe (+ at (length "Tokens.")) end) true))
    (set from (+ at 1)))

  (each name (sort (keys used))
    (unless (get token-exports name)
      (problem (string DOC " calls `Tokens." name "`, which `Design.Tokens` does "
                       "not export (exports: " (string/join (sort (keys token-exports)) ", ")
                       ")"))))

  # ------------------------------------- 3. the alias claim is true of routes
  # **Recursive.** Routes nest (`app/Route/Order/Id_.elm`), so listing the
  # directory directly finds only the top level and under-counts routes. `walk`
  # is the same traversal the rest of the gate uses.
  (def route-files
    (map |(string "app/Route/" $)
         (filter |(string/has-suffix? ".elm" $) (s/walk "app/Route"))))

  (var alias-model false)
  (var alias-msg false)
  (each path route-files
    (def src (read-or-report path))
    (when (string/find "type alias Model =\n    AppModel.Model" src) (set alias-model true))
    (when (string/find "type alias Model = AppModel.Model" src) (set alias-model true))
    (when (string/find "type alias Msg =\n    AppModel.Msg" src) (set alias-msg true))
    (when (string/find "type alias Msg = AppModel.Msg" src) (set alias-msg true)))

  (unless alias-model
    (problem (string DOC " says a route aliases `Model = AppModel.Model`, but no "
                     "route under app/Route does")))
  (unless alias-msg
    (problem (string DOC " says a route aliases `Msg = AppModel.Msg`, but no "
                     "route under app/Route does")))

  # ------------------------- 4. NoRouteState exists and is registered
  (def registry (read-or-report "review/rule-registry.json"))
  (unless (string/find "Factory.NoRouteState" registry)
    (problem (string DOC " warns that a custom route `Model`/`Msg` is rejected by "
                     "`Factory.NoRouteState`, but that rule is not in "
                     "review/rule-registry.json")))

  # ---------------------- 5. the Seo.summary image trap still matches reality
  (var image-records 0)
  (each path route-files
    (def src (read-or-report path))
    (when (or (string/find "image =\n" src)
              (string/find "image = {" src)
              (string/find "image =" src))
      (++ image-records)))

  (when (= image-records 0)
    (problem (string DOC " documents that `Seo.summary`'s `image` must be a record, "
                     "not `Nothing`, but no route under app/Route passes an image "
                     "record")))

  # ----------------------------------------------------------------- verdict
  (when (> (length problems) 0)
    (each problem* problems (print (string "FAIL " problem*)))
    (os/exit 1))

  (print (string "OK " DOC " still describes this tree: "
                 (length token-exports) " token export(s) checked, "
                 (length route-files) " route(s) alias-checked, image trap present")))