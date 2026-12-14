# A JSON reader and writer, in pure Janet.
#
# The gate needs JSON for three things: elm-review's `--report json`, the rule
# registry, and a counts baseline. All three are small, fixed-shape documents —
# none needs a compiled C extension that every CI runner would have to build.
#
# **This reads; it does not merely scan.** A text matcher over JSON is the exact
# failure this repo keeps finding: it agrees with the shape the author expected
# and says nothing about the shape that arrived. So this builds real Janet
# tables and arrays, and a malformed document raises rather than returning a
# plausible empty result.

# ---------------------------------------------------------------------------
# Decoding
# ---------------------------------------------------------------------------

(def- string-escapes
  {"\"" "\""
   "\\" "\\"
   "/" "/"
   "b" "\b"
   "f" "\f"
   "n" "\n"
   "r" "\r"
   "t" "\t"})

(defn- utf8-append
  "Append the UTF-8 encoding of code point `cp` to buffer `out`."
  [out cp]
  (cond
    (< cp 0x80)
      (buffer/push-byte out cp)

    (< cp 0x800)
      (do
        (buffer/push-byte out (bor 0xC0 (brshift cp 6)))
        (buffer/push-byte out (bor 0x80 (band cp 0x3F))))

    (< cp 0x10000)
      (do
        (buffer/push-byte out (bor 0xE0 (brshift cp 12)))
        (buffer/push-byte out (bor 0x80 (band (brshift cp 6) 0x3F)))
        (buffer/push-byte out (bor 0x80 (band cp 0x3F))))

    (do
      (buffer/push-byte out (bor 0xF0 (brshift cp 18)))
      (buffer/push-byte out (bor 0x80 (band (brshift cp 12) 0x3F)))
      (buffer/push-byte out (bor 0x80 (band (brshift cp 6) 0x3F)))
      (buffer/push-byte out (bor 0x80 (band cp 0x3F))))))

(def- hex4
  # Exactly four hex digits. `(= 4 rule)` is not a peg rule, and `range` is only
  # a peg rule *inside* `~` — outside it is numeric range and takes integers. So
  # the repetition and the character sets are both spelled out here.
  (peg/compile
    ~(capture (* (+ (range "09") (range "af") (range "AF"))
                 (+ (range "09") (range "af") (range "AF"))
                 (+ (range "09") (range "af") (range "AF"))
                 (+ (range "09") (range "af") (range "AF"))))))

(def- whitespace-byte
  # Compiled **once**. `~(set ...)` inside the loop below compiles a fresh
  # grammar on every character, and the compiled grammars are never collected
  # while the program runs: after a handful of `decode` calls the process stops
  # making progress. Hoisting it is the fix.
  (peg/compile ~(set " \t\r\n")))

(defn- skip-ws [s i]
  (var j i)
  (def n (length s))
  (while (and (< j n)
              # `peg/match` on an empty slice returns nil, but the guard has to be
              # on `j < n` *and* the match has to consume: `(string/slice s j (inc j))`
              # at `j = n-1` is one byte, and beyond that it is empty and never
              # matches, so `j` stops advancing. That is fine — but only because
              # the loop condition already stops at `n`. Checking `(<= j n)` here
              # instead was an infinite loop on empty input.
              (peg/match whitespace-byte s j))
    (++ j))
  j)

(defn- parse-string
  "Read a string starting at the opening quote. Returns [value next-index]."
  [s i]
  # `j` is advanced exactly once per iteration, in the `while` body's tail.
  #
  # The first version advanced it inside the branches *and* at the end of the
  # loop, so every character was skipped by two: it walked `"abc"` as `a`, `c`,
  # then past the closing quote into the end of the string and looped until the
  # process was killed. A single owner for the cursor is the whole fix.
  (var j (inc i))
  (def out @"")
  (def n (length s))
  # No `(string/bytes s)` here: the byte array is produced once by `decode` and
  # passed down, so indexing is O(1). Copying it per call made the parse
  # quadratic — 800 small objects took 0.19s, and a 300KB elm-review report took
  # six seconds.
  (while true
    (when (>= j n)
      (error (string "unterminated string at " i)))
    (def b (in s j))
    (cond
      # closing quote
      (= b 34) (break)

      # backslash: read the escape, advance past it, then continue
      (= b 92)
        (do
          (when (>= (+ j 2) n)
            (error (string "truncated escape at " j)))
          (def esc (string/slice s (inc j) (+ j 2)))
          (cond
            # `\uXXXX`, including surrogate pairs. The gate's own declaration
            # files carry em dashes as `\u2014`; a reader that rejected these
            # would fail on a file it had otherwise read correctly.
            (= esc "u")
              (do
                (def hex (string/slice s (+ j 2) (+ j 6)))
                (def m (peg/match hex4 hex))
                (unless m (error (string "bad \\u escape at " j)))
                (def cp (scan-number (string "0x" (first m))))
                (if (and (>= cp 0xD800) (<= cp 0xDBFF)
                         (= "\\u" (string/slice s (+ j 6) (+ j 8))))
                  (do
                    (def hex2 (string/slice s (+ j 8) (+ j 12)))
                    (def m2 (peg/match hex4 hex2))
                    (unless m2 (error (string "bad low surrogate at " j)))
                    (def lo (scan-number (string "0x" (first m2))))
                    (utf8-append out (+ 0x10000 (* (- cp 0xD800) 0x400) (- lo 0xDC00)))
                    (set j (+ j 12)))
                  (do
                    (utf8-append out cp)
                    (set j (+ j 6)))))

            # **`cond` pairs forms; it does not scope them.** A standalone
            # `(def mapped ...)` followed by `mapped` reads like an `if`, but
            # `cond` takes it as condition `(def ...)` and body `mapped` — a
            # no-op. The escape was then recognised, nothing was pushed, and `j`
            # never advanced: `"a\nb"` spun forever. Pairing the `def` with the
            # push/advance block, and letting its value be the condition, is the
            # shape that actually runs.
            (def mapped (get string-escapes esc))
              (do
                (buffer/push-string out mapped)
                (set j (+ j 2)))

            (error (string "bad escape \\" esc " at " j))))

      # an ordinary byte
      (do
        (buffer/push-byte out b)
        (++ j))))
  [(string out) (inc j)])

(def- number-body
  ~(* (any "-")
      (some (range "09"))
      (any (* "." (some (range "09"))))
      (any (* (set "eE") (any (set "+-")) (some (range "09"))))))

(def- number-grammar
  # Compiled once, for the same reason `whitespace-byte` is: a grammar built
  # inside the function is rebuilt on every call and its memory is not returned.
  (peg/compile ~(capture ,number-body)))

(defn- parse-number [s i]
  # `+` inside a peg grammar is *addition*, not "one or more" — `some` is the
  # repetition rule. With `+` the pattern never matched a digit, the cursor never
  # advanced, and the failure surfaced two tokens later as "expected , or }",
  # which blames the object parser for a number bug.
  (def m (peg/match number-grammar s i))
  (unless m (error (string "bad number at " i)))
  (def lit (first m))
  [(scan-number lit) (+ i (length lit))])

# Mutual recursion: the container parsers call back into value dispatch. Janet
# resolves bindings in definition order, so these are `var`s assigned below.
(var parse-value nil)
(var parse-object nil)
(var parse-array nil)

(defn- parse-array* [s i]
  (def items @[])
  (var j (skip-ws s i))
  (if (and (< j (length s)) (= 93 (in s j)))
    [items (inc j)]
    (do
      (while true
        (def [v next] (parse-value s j))
        (array/push items v)
        (set j (skip-ws s next))
        (when (>= j (length s)) (error "unterminated array"))
        (def c (in s j))
        (cond
          (= c 44) (set j (skip-ws s (inc j)))
          (= c 93) (break)
          (error (string "expected , or ] at " j))))
      [items (inc j)])))

(defn- parse-object* [s i]
  (def obj @{})
  (var j (skip-ws s i))
  (if (and (< j (length s)) (= 125 (in s j)))
    [obj (inc j)]
    (do
      (while true
        (set j (skip-ws s j))
        (unless (and (< j (length s)) (= 34 (in s j)))
          (error (string "expected an object key at " j)))
        (def [key after-key] (parse-string s j))
        (set j (skip-ws s after-key))
        (unless (and (< j (length s)) (= 58 (in s j)))
          (error (string "expected : at " j)))
        (def [value next] (parse-value s (inc j)))
        (put obj key value)
        (set j (skip-ws s next))
        (when (>= j (length s)) (error "unterminated object"))
        (def c (in s j))
        (cond
          (= c 44) (set j (inc j))
          (= c 125) (break)
          (error (string "expected , or } at " j))))
      [obj (inc j)])))

(defn- parse-value-core [bytes i]
  (def i (skip-ws bytes i))
  (when (>= i (length bytes)) (error "unexpected end of JSON"))
  (def c (in bytes i))
  (cond
    (= c 123) (parse-object bytes (inc i))
    (= c 91) (parse-array bytes (inc i))
    (= c 34) (parse-string bytes i)
    (= c 116)
      (do
        (unless (= "true" (string/slice bytes i (min (length bytes) (+ i 4))))
          (error (string "bad literal at " i)))
        [true (+ i 4)])
    (= c 102)
      (do
        (unless (= "false" (string/slice bytes i (min (length bytes) (+ i 5))))
          (error (string "bad literal at " i)))
        [false (+ i 5)])
    (= c 110)
      (do
        (unless (= "null" (string/slice bytes i (min (length bytes) (+ i 4))))
          (error (string "bad literal at " i)))
        [nil (+ i 4)])
    (parse-number bytes i)))

(set parse-array parse-array*)
(set parse-object parse-object*)
(set parse-value parse-value-core)

(defn decode
  "Parse `s` as JSON. Raises on a malformed document rather than guessing.

  The string is converted to a byte array **once**, and the parsers index that.
  Every parser therefore reads its input as bytes; a caller never passes a string
  here expecting per-character conversion."
  [s]
  (def bytes (buffer s))
  (def [value next] (parse-value bytes 0))
  (def rest (skip-ws bytes next))
  (unless (= rest (length bytes))
    (error (string "trailing data after JSON at " rest)))
  value)

# ---------------------------------------------------------------------------
# Encoding
# ---------------------------------------------------------------------------

(defn- encode-string [s]
  (def out @"\"")
  # **`each` over a string yields bytes (numbers), not one-character strings.**
  # Comparing them to "\n" never matched, so newlines went through the fallback
  # branch and were emitted raw — producing text that is not JSON. The cases are
  # byte values.
  (each b s
    (case b
      34 (buffer/push-string out "\\\"")
      92 (buffer/push-string out "\\\\")
      10 (buffer/push-string out "\\n")
      13 (buffer/push-string out "\\r")
      9  (buffer/push-string out "\\t")
      8  (buffer/push-string out "\\b")
      12 (buffer/push-string out "\\f")
      (buffer/push-byte out b)))
  (buffer/push-byte out 34)
  (string out))

(defn encode
  "Serialise `x` as JSON. Tables are objects; arrays and tuples are arrays.
  Pass an indent string as the second argument to pretty-print."
  [x &opt indent level]
  (default indent "")
  (default level 0)
  (def pretty (not (empty? indent)))
  (def pad (if pretty (string/repeat indent level) ""))
  (def pad-inner (if pretty (string/repeat indent (inc level)) ""))
  (def nl (if pretty "\n" ""))
  (def item-sep (if pretty (string ",\n" pad-inner) ","))
  (cond
    (nil? x) "null"
    (boolean? x) (if x "true" "false")
    (number? x) (string x)
    (string? x) (encode-string x)
    (keyword? x) (encode-string (string x))
    (buffer? x) (encode-string (string x))

    (dictionary? x)
      (do
        (def parts @[])
        (eachp [k v] x
          (array/push parts (string (encode-string (string k)) ":" (encode v indent (inc level)))))
        (if (empty? parts)
          "{}"
          (string "{" nl pad-inner (string/join parts item-sep) nl pad "}")))

    (or (array? x) (tuple? x))
      (do
        (def parts (map |(encode $ indent (inc level)) x))
        (if (empty? parts)
          "[]"
          (string "[" nl pad-inner (string/join parts item-sep) nl pad "]")))

    (error (string "cannot encode " (type x) " as JSON"))))
