# A CSS class-selector reader.
#
# Two gate checks need the same question answered — "which classes does this
# stylesheet define?" — from opposite directions. Check 11b asks whether every
# rendered class has a rule; check 11d asks whether the rule set and the
# safelist are the same set. If they used two parsers, the chain
#
#     rendered ⊆ stylesheet  and  stylesheet == safelist  ⇒  rendered ⊆ safelist
#
# would only hold by coincidence, and the checks would disagree about what
# "defines a class" means exactly when it mattered. That chain is the whole
# reason both checks exist, so the parser lives in one place.
#
# **Why this is a parser and not a substring search.** The first version of 11b
# asked `("." ++ class) in css`. It passed a stylesheet that had deleted
# `.border { ... }`, because `.border-t` and `.border-sand` were still there and
# both contain the substring `.border` — a missing base rule shipped green. The
# check agreed with the CSS instead of testing it. So this reads the selector of
# every rule, unescapes Tailwind's escaping, and compares whole class tokens.

(import ./support :prefix "s/")

# ---- comments -------------------------------------------------------------

(defn strip-comments
  "Remove `/* ... */` runs. A comment may contain braces, and the selector scan
  below takes the text between braces, so an unstripped comment body becomes a
  fake selector — `/* .fake { } */` would define `.fake`."
  [css]
  (def out @"")
  (var i 0)
  (def n (length css))
  (while (< i n)
    (if (and (< (+ i 1) n)
             (= (string/slice css i (+ i 2)) "/*"))
      (do
        (def close (string/find "*/" css (+ i 2)))
        (set i (if close (+ close 2) n)))
      (do
        (buffer/push-string out (string/slice css i (+ i 1)))
        (++ i))))
  (string out))

# ---- selector -> class tokens ---------------------------------------------

(defn- css-escape-end
  "Given `selector` and index `i` of a backslash, return [decoded next-index].
  Decodes a hex escape (`\\3a `) or a single escaped character (`\\:`)."
  [selector i]
  (def n (length selector))
  (if (>= (+ i 1) n)
    ["" (+ i 1)]
    (let [next (string/slice selector (+ i 1) (+ i 2))]
      (if (string/find next "0123456789abcdefABCDEF")
        (let [digits @""
              j (+ i 1)]
          (var k j)
          (while (and (< k n) (< (length digits) 6)
                      (string/find (string/slice selector k (+ k 1))
                                   "0123456789abcdefABCDEF"))
            (buffer/push-string digits (string/slice selector k (+ k 1)))
            (++ k))
          (var end k)
          # One whitespace terminator is consumed after a hex escape.
          (when (and (< end n)
                     (string/find (string/slice selector end (+ end 1)) " \t\n"))
            (++ end))
          [(string/from-bytes (scan-number (string "0x" (string digits)))) end])
        [next (+ i 2)]))))

(defn selector-classes
  "Class tokens in one selector, unescaped.

  Walks the selector tracking whether the cursor is inside a class token, so
  `.border:hover` yields `border` and not `border:hover`: the part after the
  colon is a pseudo-class on the element, not part of the class name.

  Escapes are literal parts of the name — `.hover\\:bg-x` is the class
  `hover:bg-x`, and `w-1\\/2` is `w-1/2` — so they are consumed by the scanner
  rather than being split out. Arbitrary values also contain CSS hex escapes
  for `:` and `.`; decoding them keeps membership an equality test."
  [selector]
  (def found @[])
  (def buf @"")
  (var in-class false)
  (def n (length selector))
  (var i 0)
  (defn flush-token []
    (when (and in-class (> (length buf) 0))
      (array/push found (string buf)))
    (set in-class false)
    (buffer/clear buf))
  (while (< i n)
    (def ch (string/slice selector i (+ i 1)))
    (cond
      (= ch "\\")
        (let [decoded (css-escape-end selector i)]
          (when in-class (buffer/push-string buf (get decoded 0)))
          (set i (get decoded 1)))

      (and (= ch ".") (not in-class))
        (do
          (set in-class true)
          (buffer/clear buf)
          (++ i))

      (and in-class (or (string/find ch "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
                        (> (length ch) 1)))
        (do (buffer/push-string buf ch) (++ i))

      (do (flush-token) (++ i))))
  (flush-token)
  found)

(defn css-classes
  "Every class token that appears as a selector anywhere in the stylesheet.

  Takes the text immediately before each `{` — starting at the previous brace,
  so a rule nested inside an `@media` or `@layer` block is still seen — and
  extracts class tokens from it. It does NOT split the prelude on `,` before
  unescaping: arbitrary values escape their commas (`\\,`), so a plain split
  tears one selector into fragments and reports classes that do not exist.

  **Do not skip declaration blocks.** The first version jumped from each `{` to
  its matching `}`, which is correct only for flat stylesheets. Tailwind nests
  variant rules inside `@media (hover: hover)` and utility rules inside
  `@layer utilities`, so skipping a block discarded every rule inside it:
  `hover:bg-accent-hover` and `mx-auto` vanished from the parsed set and the
  check reported them as missing from a stylesheet that defines them. Treating
  braces as plain segment boundaries — the same thing the reference regex did —
  walks every nesting level."
  [css]
  (def stripped (strip-comments css))
  (def found @{})
  (var i 0)
  (def n (length stripped))
  (var segment-start 0)
  (while (< i n)
    (def ch (string/slice stripped i (+ i 1)))
    (cond
      (= ch "{")
        (do
          (def prelude (string/trim (string/slice stripped segment-start i)))
          (unless (string/has-prefix? "@" prelude)
            (each cls (selector-classes prelude)
              (put found cls true)))
          (set segment-start (+ i 1))
          (++ i))
      (= ch "}")
        (do (set segment-start (+ i 1)) (++ i))
      (++ i)))
  found)

# ---- built HTML -> class tokens ------------------------------------------

(defn unescape-html
  "Decode the five entities that can appear in a `class` attribute. A class name
  never contains `&` unencoded, so this is only needed for markup like
  `class=\"\\[a&gt;b\\]\"` — rare, but it is the difference between a real class
  and a token that never matches."
  [text]
  (var out text)
  # **Argument order, not threading.** `string/replace-all` is
  # `(patt subst str)`, so `(-> text (string/replace-all "&quot;" "\""))` threads
  # `text` into the *pattern* slot and replaces the string `"` inside `&quot;`.
  # It returned garbage that produced a `&` class token. Spelling the order out
  # is the fix.
  (each [entity replacement]
         [["&quot;" "\""] ["&#39;" "'"] ["&lt;" "<"] ["&gt;" ">"] ["&amp;" "&"]]
    (set out (string/replace-all entity replacement out)))
  out)

(defn- class-values
  "The raw text of every class attribute value in `text`."
  [text]
  (def values @[])
  (var from 0)
  (while true
    (def at (string/find "class=\"" text from))
    (if (not at) (break))
    (def value-start (+ at 7))
    (def value-end (string/find "\"" text value-start))
    (if (not value-end) (break))
    (array/push values (string/slice text value-start value-end))
    (set from (+ value-end 1)))
  values)

(defn rendered-classes
  "Class token -> first file it appeared in, relative to `dist`."
  [dist]
  (def seen @{})
  (each rel (s/walk dist)
    (when (string/has-suffix? ".html" rel)
      (def text (try (s/slurp (s/join dist rel)) ([_] nil)))
      (when text
        (each value (class-values text)
          (each name (string/split " " (unescape-html value))
            (when (> (length name) 0)
              (unless (get seen name)
                (put seen name rel))))))))
  seen)
