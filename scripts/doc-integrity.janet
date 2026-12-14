#!/usr/bin/env janet
# Doc integrity: the checks that keep the docs from lying.
#
# Checks 13, 14, 15, 21, 22 and 23 of the gate, extracted so the whole-tree gate
# and the change-scoped check run the same code (ADR 0016: a check that exists in
# only one of the two is a drift bug).
#
#   13. The comment allowlist matches reality, in both directions.
#   14. Every markdown link, backticked repo path and ADR citation resolves.
#   15. Every domain type is named in GLOSSARY.md, in both directions.
#   21. The self-test row counts stated in GUARANTEES.md and GATE.md are true.
#   22. Every control's rendered label is asserted by a view test.
#   23. The harness never calls `sed -i`.
#
# Prints one `OK <n>: <summary>` or `FAIL <n>: <reason>` per check. Exit 1 if any
# failed.
#
# Usage:
#     janet scripts/doc-integrity.janet [--only=13,14,15]

(import ./janet/lib/support :prefix "s/")

(def DOCS
  @["AGENTS.md"
    "README.md"
    "CONVENTIONS.md"
    "GLOSSARY.md"
    "docs/GATE.md"
    "docs/GUARANTEES.md"
    "docs/ADDING_A_PAGE.md"
    "docs/AGENT-STACKS.md"
    "docs/adr/README.md"
    "docs/lint-opt-outs.md"
    "docs/coding-standards.md"
    "docs/COMPARISON.md"
    "docs/RETRO.md"
    ".claude/skills/delete-comment/SKILL.md"])

# A doc added to `docs/` and forgotten in DOCS is checked by nothing, which is
# the same "derived vs trusted" mistake as a hand-written count. ADRs are
# excluded from link checking on purpose: they are append-only records, and a
# link that pointed at a file renamed ten commits later is a true record of that
# moment, not a stale pointer to fix.
#
# **The harness path flips to `.janet` with the port.** The check derives its
# numbers from whatever file the gate actually runs, so this constant names that
# file and nothing else.
(def HARNESS "scripts/self-test.janet")

(def EXTERNAL @["http://" "https://" "mailto:"])

# ---- small text helpers ---------------------------------------------------

(defn ascii-lower
  "Lowercase ASCII letters. `string/ascii-lower` does this, but it is spelled out
  here once so slugs and label comparisons share one definition."
  [text]
  (string/ascii-lower text))

(defn starts-with-any? [text prefixes]
  (not (nil? (find |(string/has-prefix? $ text) prefixes))))

(defn count-of [needle text]
  (var n 0)
  (var from 0)
  (while true
    (def at (string/find needle text from))
    (if (not at) (break))
    (++ n)
    (set from (+ at 1)))
  n)

(defn slice-from [text start]
  (if (>= start (length text)) "" (string/slice text start)))

(defn lines-of [text]
  (string/split "\n" text))

# ---- 14: heading anchors --------------------------------------------------

(defn slug
  "GitHub's heading anchor: lowercase, drop punctuation, spaces to hyphens."
  [heading]
  (def lowered (ascii-lower (string/trim heading)))
  (def out @"")
  (each byte (string/bytes lowered)
    # `\w` in the original regex is [A-Za-z0-9_] plus non-ASCII letters; keeping
    # bytes above 0x7f preserves accented heading text instead of dropping it.
    (when (or (and (>= byte 48) (<= byte 57))
              (and (>= byte 97) (<= byte 122))
              (= byte 95)
              (= byte 32)
              (= byte 45)
              (>= byte 128))
      (buffer/push-byte out byte)))
  (string/replace-all " " "-" (string/trim (string out))))

(defn anchors
  "Every heading anchor a page defines."
  [body]
  (def found @{})
  (each line (lines-of body)
    (when (string/has-prefix? "#" line)
      # 1-6 `#`, then whitespace, then the heading text.
      (var hashes 0)
      (while (and (< hashes (length line)) (= "#" (string/slice line hashes (+ hashes 1))))
        (++ hashes))
      (when (and (>= hashes 1) (<= hashes 6) (< hashes (length line)))
        (def after (string/slice line hashes))
        (def trimmed (string/triml after))
        (when (and (> (length trimmed) 0) (> (length after) (length trimmed)))
          (put found (slug trimmed) true)))))
  found)

# ---- 13: the comment allowlist --------------------------------------------

(defn has-non-docs-comment
  "True when the module has a comment that is not a `@docs` block.

  ADR 0014 permits the `@docs` line because Elm requires it to expose a module's
  values; everything else needs an allowlist entry."
  [body]
  (var found false)

  # `--` line comments.
  (each line (lines-of body)
    (when (string/has-prefix? "--" (string/triml line)) (set found true)))

  # `{-| ... -}` blocks: legal only when they carry `@docs`. `{- ... -}` blocks
  # that are not `{-|` are always a violation.
  #
  # **One block per iteration.** A single scan that treats every `{-` as a doc
  # block reads `{(--}` style content correctly but then checks each block's
  # body against `@docs`; the version that flagged every `{-|` block was reading
  # the module's own `{-| ... -}` documentation as a violation because it tested
  # the text *after* the closing `-}`.
  (var at 0)
  (while true
    (def open-at (string/find "{-" body at))
    (if (not open-at) (break))
    (def close-at (string/find "-}" body (+ open-at 2)))
    (def stop (or close-at (length body)))
    (def is-doc (= "|" (string/slice body (+ open-at 2) (+ open-at 3))))
    (def inner (string/slice body (+ open-at (if is-doc 3 2)) stop))
    (when (or (not is-doc) (not (string/find "@docs" inner)))
      (set found true))
    (set at (if close-at (+ close-at 2) (length body))))
  found)

(defn comment-allowlist
  "Check 13: the allowlist in Factory.NoComment describes reality.

  The rule enforces one direction (a comment in an unlisted file fails). This is
  the other direction, and it is the one that rots: a file whose comments were
  deleted but which stays listed looks handled and is not.

  A failed parse must never read as a pass. An earlier version of this check used
  a pattern that matched neither block, produced two empty lists, and printed
  \"allowlist matches reality: 0 app files\" while the gate went green."
  []
  (def problems @[])
  (defn problem [msg] (array/push problems msg))

  (def adr "docs/adr/0014-comments-are-adrs.md")
  (cond
    (not (s/exists? adr))
      (problem (string adr " is missing"))
    (not (string/find "allowlist" (s/slurp adr)))
      (problem "ADR 0014 does not describe the comment allowlist"))

  (def rule "review/src/Factory/NoComment.elm")
  (unless (s/exists? rule)
    (problem "Factory.NoComment.elm is missing"))

  (def source (or (s/slurp-maybe rule) ""))
  (def at (string/find "allowlist" source))
  (def eq (if at (string/find "=" source at) nil))
  (def open-at (if eq (string/find "[" source eq) nil))
  (def close-at (if open-at (string/find "]" source open-at) nil))
  (def block (if (and at eq open-at close-at)
               (string/slice source (+ open-at 1) close-at)
               ""))
  (unless (and at eq open-at close-at)
    (problem "could not parse the allowlist from Factory.NoComment"))
  (def listed @[])
  (var from 0)
  (while true
    (def quote-at (string/find "\"" block from))
    (if (not quote-at) (break))
    (def end-at (string/find "\"" block (+ quote-at 1)))
    (if (not end-at) (break))
    (def value (string/slice block (+ quote-at 1) end-at))
    (when (string/has-suffix? ".elm" value) (array/push listed value))
    (set from (+ end-at 1)))

  # Every listed file must exist and must still have a comment.
  (each path listed
    (if (not (s/exists? path))
      (problem (string "allowlist names " path ", which does not exist"))
      (unless (has-non-docs-comment (s/slurp path))
        (problem (string "allowlist names " path ", but it has no comments left — "
                         "delete the entry")))))

  # Every source file with a non-docs comment must be listed, or the rule is not
  # the thing enforcing the ban.
  (each root ["src" "app" "tests" "review/src"]
    (when (os/stat root)
      (each rel (s/walk root)
        (when (string/has-suffix? ".elm" rel)
          (def path (string root "/" rel))
          (when (and (has-non-docs-comment (s/slurp path))
                     (not (s/in-set? path listed)))
            (problem (string path " has a non-docs comment but is not on the "
                             "allowlist — the rule would reject it")))))))

  [problems (string "allowlist matches reality: " (length listed) " app files")])

# ---- 14: doc pointers -----------------------------------------------------

(defn adr-names
  "Every ADR file name, read once."
  []
  (if (os/stat "docs/adr")
    (filter |(string/has-suffix? ".md" $) (os/dir "docs/adr"))
    @[]))

(defn all-docs []
  (def base @[])
  (each listed DOCS (array/push base listed))
  # `docs/*.md` not already listed.
  (when (os/stat "docs")
    (each name (os/dir "docs")
      (when (string/has-suffix? ".md" name)
        (def path (string "docs/" name))
        (unless (s/in-set? path base) (array/push base path)))))
  (each name (adr-names)
    (when (not= name "README.md")
      (array/push base (string "docs/adr/" name))))
  base)

(defn path-char?
  "One byte Python's `[A-Za-z0-9_./-]` accepts. Wildcards and `<placeholder>`
  names are deliberately *not* paths: `app/Route/*.elm` and `src/Page/<Name>.elm`
  are shapes the doc describes, not files it promises exist, and treating them as
  literal paths fails a correct doc."
  [byte]
  (or (and (>= byte 48) (<= byte 57))
      (and (>= byte 65) (<= byte 90))
      (and (>= byte 97) (<= byte 122))
      (= byte 95) (= byte 46) (= byte 47) (= byte 45)))

(defn backticked-path?
  "Whether `candidate` is a repo path the docs promise exists: a known top-level
  directory, and a file extension the tree actually uses."
  [candidate]
  (def dirs @["docs/" "skills/" "review/" "scripts/" "src/" "app/" "canary/"])
  (def extensions @[".md" ".json" ".elm" ".sh" ".py" ".js" ".janet"])
  (and (starts-with-any? candidate dirs)
       (not (nil? (find |(string/has-suffix? $ candidate) extensions)))
       (> (length candidate) 0)
       (nil? (find (fn [b] (not (path-char? b))) (string/bytes candidate)))))

(defn doc-pointers
  "Check 14: every pointer in the docs resolves.

  Navigation is the expensive part of an agent session. A pointer to a renamed
  file costs a full exploration loop, and the agent concludes the doc is wrong
  about everything, not just that path."
  []
  (def problems @[])
  (defn problem [msg] (array/push problems msg))
  (def docs (all-docs))
  (def adrs (adr-names))

  (each doc-path docs
    (def body (s/slurp-maybe doc-path))
    (if (not body)
      (problem (string doc-path " is missing"))
      (do
        (def base (do
                    (def parts (string/split "/" doc-path))
                    (if (> (length parts) 1)
                      (string/join (slice parts 0 (- (length parts) 1)) "/")
                      "")))

        # `[label](target)`
        (var from 0)
        (while true
          (def open-at (string/find "](" body from))
          (if (not open-at) (break))
          (def close-at (string/find ")" body (+ open-at 2)))
          (if (not close-at) (break))
          (def target (string/slice body (+ open-at 2) close-at))
          (set from (+ close-at 1))
          (cond
            (starts-with-any? target EXTERNAL) nil
            # An intra-page anchor is a pointer too, and one no other check looks
            # at. A renamed heading would otherwise leave a dead link nothing
            # reports.
            (string/has-prefix? "#" target)
              (when (and (> (length target) 1)
                         (not (get (anchors body) (string/slice target 1))))
                (problem (string doc-path " links to " target
                                 ", which is not a heading in that page")))
            (do
              (def joined (if (= base "") target (string base "/" target)))
              (unless (os/stat joined)
                (problem (string doc-path " links to " target ", which does not exist"))))))

        # A backticked repo path is a pointer too. Only paths with an extension,
        # so prose like `src/` is not guessed at.
        #
        # **ADRs are append-only records.** An ADR written before the Python and
        # shell scripts were ported to Janet names `scripts/verify.sh` as a true
        # statement about that moment; rewriting history to keep a path check
        # green is exactly what the ADR rules forbid. So a backticked path is a
        # claim only in living docs; ADR numbers are still checked below.
        (unless (string/has-prefix? "docs/adr/" doc-path)
          (var tick 0)
          (while true
            (def open-at (string/find "`" body tick))
            (if (not open-at) (break))
            (def close-at (string/find "`" body (+ open-at 1)))
            (if (not close-at) (break))
            (def candidate (string/slice body (+ open-at 1) close-at))
            (set tick (+ close-at 1))
            (when (and (backticked-path? candidate) (not (os/stat candidate)))
              (problem (string doc-path " names " candidate ", which does not exist")))))

        # **"See ADR NNNN" is a pointer, and it was unchecked.** A citation is how
        # a doc hands off its reasoning: the reader is told the decision is
        # recorded, follows the number, and finds nothing — or finds an unrelated
        # decision under that number. Both have happened in this tree, and both
        # were written by an agent: a number is easy to invent and invisible to
        # every other check.
        #
        # `Cookout's ADR 0170` is somebody else's numbering; checking it against
        # this repo's files would be a false positive. A possessive in front names
        # another project's record.
        (var cite 0)
        (while true
          (def at (string/find "ADR " body cite))
          (if (not at) (break))
          (set cite (+ at 1))
          (def number (string/slice body (+ at 4) (+ at 8)))
          (def four-digits
            (and (= (length number) 4)
                 (not (nil? (peg/match ~(some (range "09")) number)))))
          (when four-digits
            # Lookbehind: `'s ` immediately before `ADR` means another project's.
            # The marker is three bytes, not four — comparing four bytes to a
            # three-byte string made every possessive citation look like ours, so
            # `Cookout's ADR 0170` was reported as a missing local ADR.
            (def before (string/slice body (max 0 (- at 3)) at))
            (unless (= before "'s ")
              (unless (= number "0000")
                (def prefix (string number "-"))
                (unless (not (nil? (find |(string/has-prefix? prefix $) adrs)))
                  (problem (string doc-path " cites ADR " number
                                   ", which does not exist"))))))))))

  [problems (string "every doc pointer and ADR citation resolves ("
                    (length docs) " docs)")])

# ---- 15: the glossary -----------------------------------------------------

(defn elm-sources
  "`[relative-path text]` for every `.elm` file under `dir`."
  [dir]
  (if (not (os/stat dir))
    @[]
    (map |(let [p (string dir "/" $)] [p (s/slurp p)])
         (filter |(string/has-suffix? ".elm" $) (s/walk dir)))))

(defn type-declarations
  "Capitalised names a source declares with `type` or `type alias` at line start."
  [body]
  (def names @[])
  (each line (lines-of body)
    (def at (cond
              (string/has-prefix? "type alias " line) (length "type alias ")
              (string/has-prefix? "type " line) (length "type ")
              nil))
    (when at
      (var end at)
      (while (and (< end (length line))
                  (or (not (nil? (string/find (string/slice line end (+ end 1))
                                              "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")))
                      false))
        (++ end))
      (def name (string/slice line at end))
      (when (and (> (length name) 0)
                 (not (nil? (string/find (string/slice name 0 1)
                                         "ABCDEFGHIJKLMNOPQRSTUVWXYZ"))))
        (array/push names name))))
  names)

(defn table-cells
  "Cells of a markdown table row, trimmed. nil when the line is not a table row."
  [row]
  (unless (string/has-prefix? "|" row) (break nil))
  (def inner (if (and (string/has-suffix? "|" row) (> (length row) 1))
               (string/slice row 1 (- (length row) 1))
               (string/slice row 1)))
  (map string/trim (string/split "|" inner)))

(defn glossary
  "Check 15: the glossary names the real things, both directions.

  The glossary is the naming authority. That discipline is only real if something
  fails when it is skipped. Without this, renaming `RemoteData` to `Remote` leaves
  an authority that says the wrong word, and an authority that is wrong once is
  ignored thereafter."
  []
  (unless (s/exists? "GLOSSARY.md")
    (break [@["GLOSSARY.md is missing"] ""]))

  (def body (s/slurp "GLOSSARY.md"))
  (def problems @[])

  (def declared @[])
  (each [_ text] (elm-sources "src/Domain")
    (each name (type-declarations text)
      (array/push declared name)))
  (def distinct @{})
  (each name declared (put distinct name true))

  (each name (sort (keys distinct))
    (unless (string/find (string "**" name "**") body)
      (array/push problems (string "src/Domain declares " name
                                   ", which GLOSSARY.md does not name"))))

  # Every row the glossary marks as a `type` must be a real declaration.
  (def sources @[])
  (each [_ text] (elm-sources "src") (array/push sources text))

  (defn declared-type? [term]
    (not (nil? (find |(not (nil? (string/find (string "type " term) $))) sources)))
      )

  (defn declares-exactly? [term source]
    # `type Term` or `type alias Term`, at a word boundary.
    (var from 0)
    (var found false)
    (while (and (not found) (< from (length source)))
      (def at (string/find "type " source from))
      (if (not at) (break))
      (def after (+ at (length "type ")))
      (def maybe-alias (string/slice source after (+ after (length "alias "))))
      (def start (if (= maybe-alias "alias ") (+ after (length "alias ")) after))
      (def candidate (string/slice source start (min (length source) (+ start (length term)))))
      (when (= candidate term)
        # Must be followed by a non-word byte.
        (def next-at (+ start (length term)))
        (def next (if (< next-at (length source))
                    (string/slice source next-at (+ next-at 1))
                    ""))
        (unless (not (nil? (string/find next
                                       "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")))
          (set found true)))
      (set from (+ at 1)))
    found)

  (each row (lines-of body)
    (def cells (table-cells row))
    (when (and cells (>= (length cells) 2) (= (get cells 1) "type"))
      (def cleaned (string/trim (string/replace-all "*" "" (get cells 0))))
      (unless (not (nil? (find |(declares-exactly? cleaned $) sources)))
        (array/push problems (string "GLOSSARY.md calls " cleaned
                                     " a type, but src declares no such type")))
      # A type row is approved only with a dated citation. A type is the point at
      # which a word stops being prose and becomes the code's vocabulary, so an
      # uncited one is a word nobody decided on.
      (unless (string/find "Approved:" row)
        (array/push problems (string "GLOSSARY.md calls " cleaned
                                     " a type without an Approved: citation — a "
                                     "type is the code's vocabulary, so it needs "
                                     "a dated decision")))))

  [problems (string "glossary names " (length distinct) " domain type(s)")])

# ---- 21: the harness row counts -------------------------------------------

# The shell harness named its rows with a function call; the Janet harness names
# them with the first element of a table row. Same five verdicts, same counts.
(def helper-kinds
  @{"run_one" "one" "run_holds" "holds" "run_shows" "shows"
    "run_user_break" "user-break" "run_green" "green"})

(def helpers @["run_one" "run_holds" "run_shows" "run_user_break" "run_green"])

(defn flatten
  "Collapse whitespace and markdown emphasis.

  The claim is a number, not a line break or a font. GATE.md writes `*hold*` and
  re-wraps its paragraph; neither may make a stated count invisible to this check."
  [text]
  (def out @"")
  (var i 0)
  (while (< i (length text))
    (def ch (string/slice text i (+ i 1)))
    (if (= ch "*")
      # Drop a single `*`; a `**bold**` pair collapses to its inner text.
      (++ i)
      (do (buffer/push-string out ch) (++ i))))
  (def collapsed (string out))
  # Whitespace runs to one space.
  (def result @"")
  (var j 0)
  (var in-space false)
  (while (< j (length collapsed))
    (def ch (string/slice collapsed j (+ j 1)))
    (def space? (or (= ch " ") (= ch "\t") (= ch "\n") (= ch "\r")))
    (if space?
      (do (unless in-space (buffer/push-string result " ")) (set in-space true))
      (do (buffer/push-string result ch) (set in-space false)))
    (++ j))
  (string result))

(defn number-before
  "The integer that precedes `phrase` in `text`, or nil."
  [phrase text]
  (var found nil)
  (var from 0)
  (while true
    (def at (string/find phrase text from))
    (if (not at) (break))
    (set from (+ at 1))
    # Walk backwards over digits, then over the space before them.
    (var end at)
    (while (and (> end 0)
                (= " " (string/slice text (- end 1) end)))
      (-- end))
    (var start end)
    (while (and (> start 0)
                (or (not (nil? (string/find (string/slice text (- start 1) start)
                                            "0123456789")))
                    false))
      (-- start))
    (when (< start end)
      (set found (scan-number (string/slice text start end)))))
  found)

(defn harness-rows
  "GUARANTEES.md states how many rows the harness contains, and that number is
  the file's central promise: the count is the reader's only cue for how much of
  the gate has been adversarially tested. It said \"29 rows\" while the script had
  34, because adding a row is a local edit and updating a sentence in another file
  is not.

  A number that describes a file can be derived from that file, so it is. The
  parse is deliberately loose — the row helpers and their counts — because the
  claim being checked is the total, not the wording around it."
  []
  (def script (s/slurp-maybe HARNESS))
  (unless script
    (break [@[(string HARNESS " is missing")] ""]))

  # `run_green` is a fifth verdict: the tree is *correct* and the gate must stay
  # green. `run_one` cannot express that, because a green gate satisfies "the
  # expected string is absent" trivially.
  (def counts @{})
  (each helper helpers (put counts helper 0))
  (each line (lines-of script)
    (each helper helpers
      (def kind (get helper-kinds helper))
      (def marker (string "  @[\"" kind "\" "))
      (when (string/has-prefix? marker line)
        (put counts helper (inc (get counts helper))))))
  (var actual 0)
  (each helper helpers (set actual (+ actual (get counts helper))))
  (put counts "rows" actual)

  # **Each count is a labelled claim, and each document states the same ones.**
  # Matching a whole sentence with one pattern drifted twice while this was being
  # written: inserting a `run_green` clause into the middle of the prose broke the
  # pattern and the check reported "no row count stated" — true of the pattern and
  # false of the page. Each phrase below captures the number that precedes it, so
  # a document can be re-wrapped, re-ordered or extended and still be read. What
  # it cannot do is change a number.
  # Each key maps to the *phrasings* either document may use for it. `run_one`
  # has two — GATE.md says "asserted to be caught", GUARANTEES.md says "asserted
  # to fail" — and they are alternatives, not two claims. A flat list where the
  # first phrasing that matched won made the check report "no longer states the
  # run_one count" for the one document that words it the other way.
  (def claims
    @{"rows" @[" rows"]
      "run_one" @[" asserted to be caught" " asserted to fail"]
      "run_holds" @[" asserted to hold"]
      "run_shows" @[" asserted to print an invariant"]
      "run_user_break" @[" asserted to turn the gate red"]
      "run_green" @[" asserted to leave a correct tree green"]})

  (def problems @[])
  (def checked @[])
  (each [name path] [["GUARANTEES.md" "docs/GUARANTEES.md"]
                     ["GATE.md" "docs/GATE.md"]]
    (def body (flatten (or (s/slurp-maybe path) "")))
    (eachp [key phrases] claims
      (var stated nil)
      (each phrase phrases
        (unless stated (set stated (number-before phrase body))))
      (cond
        (not stated)
          (array/push problems (string name " no longer states the " key " count"))
        (not= stated (get counts key))
          (array/push problems (string name " claims " stated " for " key
                                       ", but the harness has " (get counts key)))
        nil))
    (array/push checked name))

  (when (> (length problems) 0)
    (break [problems ""]))

  (def breakdown (string/join (map |(string (get counts $) " " $) helpers) ", "))
  [@[] (string actual " self-test rows (" breakdown
               ") match GUARANTEES.md and GATE.md")])

# ---- 22: control labels ---------------------------------------------------

(defn control-labels
  "ADR 0020 says a control's label is a claim the suite must hold. That rule was
  applied to the controls that revealed it and not to the surface it describes:
  relabelling the Save button \"Delete account\" left 46 tests passing and the gate
  green, because no test named the rendered text.

  The substitute for a rule that cannot see meaning is a check that the text is
  *asserted somewhere*. This derives every literal label a control renders and
  requires it in a `Selector.text` assertion in the view tests.

  Counting a bare substring would be blind in exactly the way that matters:
  \"Save\" appears five times in `UpdateTest.elm` already, as part of
  `ClickedSaveAccount`. The label was still unasserted. So the test must be a
  rendered-text assertion, not a mention."
  []
  (def page-dir "src/Page")
  (def pages
    (if (os/stat page-dir)
      (sort (map |(string page-dir "/" $)
                 (filter |(string/has-suffix? ".elm" $) (s/walk page-dir))))
      @[]))
  (def view-tests (or (s/slurp-maybe "tests/ViewTest.elm") ""))

  # Every `Selector.text "..."` assertion.
  (def asserted @{})
  (var from 0)
  (while true
    (def at (string/find "Selector.text" view-tests from))
    (if (not at) (break))
    (set from (+ at 1))
    (def quote-at (string/find "\"" view-tests (+ at 1)))
    (when quote-at
      (def end-at (string/find "\"" view-tests (+ quote-at 1)))
      (when end-at
        (put asserted (string/slice view-tests (+ quote-at 1) end-at) true))))

  # Labels: `Tokens.button X "label"` and `Tokens.link { ... label = "..." }`.
  (def labels @[])
  (each page pages
    (def source (s/slurp page))
    (def name (last (string/split "/" page)))

    # `Tokens.button` then arguments; the last quoted string before the next
    # `Tokens.` call is the label. Walking forward byte by byte is how a
    # regex-free scanner finds "the argument list" without a grammar for Elm.
    (var scan 0)
    (while true
      (def at (string/find "Tokens.button" source scan))
      (if (not at) (break))
      (set scan (+ at 1))
      (def window (string/slice source at (min (length source) (+ at 400))))
      # The first quoted string in this call's window, skipping the marker itself.
      (def quote-at (string/find "\"" window))
      (when quote-at
        (def end-at (string/find "\"" window (+ quote-at 1)))
        (when end-at
          (array/push labels [name (string/slice window (+ quote-at 1) end-at)]))))

    (var scan2 0)
    (while true
      (def at (string/find "Tokens.link" source scan2))
      (if (not at) (break))
      (set scan2 (+ at 1))
      (def window (string/slice source at (min (length source) (+ at 400))))
      (def label-at (string/find "label" window))
      (when label-at
        (def eq (string/find "=" window label-at))
        (when eq
          (def quote-at (string/find "\"" window eq))
          (when quote-at
            (def end-at (string/find "\"" window (+ quote-at 1)))
            (when end-at
              (array/push labels [name (string/slice window (+ quote-at 1) end-at)])))))))

  (def missing
    (filter |(not (get asserted (get $ 1))) labels))
  (when (> (length missing) 0)
    (break [ (map |(string "a control's label is not asserted by any view test: "
                           (get $ 0) ": " (string/format "%p" (get $ 1)))
                  missing)
            ""]))

  [@[] (string (length labels) " control labels each named by a view test")])

# ---- 23: portable mutations ----------------------------------------------

(defn portable-mutations
  "Check 23: the harness never calls `sed -i`.

  BSD and GNU disagree on `sed -i`, so a row written on a Mac no-ops on Linux. A
  documented hazard with no check is a hazard waiting for the next edit. This
  derives the claim: the only sanctioned way to edit a copy is `mutate`, which
  writes through a temp file on both platforms."
  []
  (def script (s/slurp-maybe HARNESS))
  (unless script
    (break [@[(string HARNESS " is missing")] ""]))

  (def problems @[])
  (var number 0)
  (each line (lines-of script)
    (++ number)
    # The row that proves this check works writes the forbidden spelling on
    # purpose, inside a quoted mutation, so the string appears in this file.
    # Exempt only that construction: a line whose `sed -i` sits inside a `printf`
    # payload being appended to a *copy*, never executed here.
    (def skip
      (or (and (string/find "printf" line) (string/find "sed -i" line))
          (string/has-prefix? "#" (string/triml line))
          # The third argument of a row is the message the gate must print, in
          # double quotes; the mutation itself is the second, in single quotes.
          # So `sed -i` in a double-quoted argument is prose about the check, not
          # a call to sed.
          (and (> (length line) 0)
               (= " " (string/slice line 0 1))
               (let [trimmed (string/triml line)]
                 (and (> (length trimmed) 0)
                      (= "\"" (string/slice trimmed 0 1)))))))
    (unless skip
      (when (string/find "sed -i" line)
        (array/push problems (string HARNESS ":" number
                                     " calls `sed -i`, which no-ops on Linux; "
                                     "use `mutate` instead")))))
  [problems "every harness mutation is portable"])

# ---- driver -------------------------------------------------------------

(defn main [& args]
  (def argv (slice args 1))
  (var only nil)
  (each arg argv
    (when (string/has-prefix? "--only=" arg)
      (def list (string/slice arg (length "--only=")))
      (def wanted @{})
      (each part (string/split "," list)
        (when (> (length part) 0) (put wanted (scan-number part) true)))
      (set only wanted)))

  (def checks
    @[["13" comment-allowlist]
      ["14" doc-pointers]
      ["15" glossary]
      ["21" harness-rows]
      ["22" control-labels]
      ["23" portable-mutations]])

  (var failed 0)
  (each [number check] checks
    (when (or (not only) (get only (scan-number number)))
      (def [problems summary] (check))
      (if (> (length problems) 0)
        (do
          (each problem problems (print (string "FAIL " number ": " problem)))
          (++ failed))
        (print (string "OK " number ": " summary)))))

  (os/exit (if (> failed 0) 1 0)))