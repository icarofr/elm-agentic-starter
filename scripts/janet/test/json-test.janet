# Tests for the in-repo JSON reader.
#
# These exist because the parser is the one piece of the scripting layer every
# check depends on, and a JSON reader that is subtly wrong is invisible: it
# returns a plausible table, the check passes, and the gate is green for the
# wrong reason. Each case below is a shape that appears in a real input, or a
# shape a wrong implementation returns instead of raising.

(import ../lib/json :prefix "j/")

(var failures 0)

(defn note-progress [mark]
  (printf "%s" mark) (flush))

# **`deep=`, not `=`, for containers.** `=` compares arrays and tables by
# identity, so two freshly parsed, structurally identical tables compare unequal
# and every container assertion fails while printing two identical values.
(defn check [name want got]
  (note-progress ".")
  (unless (deep= want got)
    (++ failures)
    (printf "\nFAIL %s\n  want: %p\n  got:  %p" name want got)))

(defn raises? [name thunk]
  (note-progress ",")
  (def raised
    (try
      (do (thunk) false)
      ([_err] true)))
  (unless raised
    (++ failures)
    (printf "\nFAIL %s — expected an error, got a value" name)))

# ---- scalars -------------------------------------------------------------
(check "integer" 1 (j/decode "1"))
(check "negative" -42 (j/decode "-42"))
(check "float" 1.5 (j/decode "1.5"))
(check "exponent" 1500 (j/decode "1.5e3"))
(check "true" true (j/decode "true"))
(check "false" false (j/decode "false"))
(check "null" nil (j/decode "null"))

# ---- strings and escapes -------------------------------------------------
(check "simple string" "abc" (j/decode "\"abc\""))
(check "newline escape" "a\nb" (j/decode "\"a\\nb\""))
(check "tab escape" "a\tb" (j/decode "\"a\\tb\""))
(check "escaped quote" "q\"q" (j/decode "\"q\\\"q\""))
(check "escaped backslash" "b\\s" (j/decode "\"b\\\\s\""))
(check "empty string" "" (j/decode "\"\""))

# The gate's own declaration files carry em dashes as `\u2014`. A reader that
# skipped these would fail on `rendered-types.json` while looking like it had
# parsed the file.
(check "unicode escape" "a—b" (j/decode "\"a\\u2014b\""))

# ---- containers ----------------------------------------------------------
(check "empty object" @{} (j/decode "{}"))
(check "empty array" @[] (j/decode "[]"))
(check "flat object" @{"a" 1} (j/decode "{\"a\":1}"))
(check "nested object" @{"a" @{"b" 2}} (j/decode "{\"a\":{\"b\":2}}"))
(check "array of numbers" @[1 2 3] (j/decode "[1,2,3]"))
(check "mixed array" @[1 "two" true nil] (j/decode "[1,\"two\",true,null]"))
(check "object in array" @[@{ "a" 1 }] (j/decode "[{\"a\":1}]"))

# The whitespace shape elm-review actually emits.
(check "pretty printed" @{"a" 1}
  (j/decode "{\n  \"a\": 1\n}"))

# ---- the report shape the gate reads ------------------------------------
(def report
  (j/decode
    "{\"errors\":[{\"path\":\"a.elm\",\"errors\":[{\"rule\":\"R.One\"},{\"rule\":\"R.Two\"}]},{\"path\":\"b.elm\",\"errors\":[]}]}"))

(check "report paths" @["a.elm" "b.elm"]
  (map |(get $ "path") (get report "errors")))
(check "report rules" @["R.One" "R.Two"]
  (map |(get $ "rule") (get (get (get report "errors") 0) "errors")))

# ---- malformed input must raise -----------------------------------------
# Every one of these is a document a text matcher would happily "read".
(raises? "unterminated object" (fn [] (j/decode "{\"a\":1")))
(raises? "unterminated array" (fn [] (j/decode "[1,2")))
(raises? "unterminated string" (fn [] (j/decode "\"abc")))
(raises? "trailing data" (fn [] (j/decode "1 2")))
(raises? "bad escape" (fn [] (j/decode "\"a\\qb\"")))
(raises? "key without colon" (fn [] (j/decode "{\"a\" 1}")))
(raises? "empty input" (fn [] (j/decode "")))
(raises? "bare word" (fn [] (j/decode "nope")))
(raises? "lone bracket" (fn [] (j/decode "]")))

# ---- encode --------------------------------------------------------------
(check "encode object" "{\"a\":1}" (j/encode {"a" 1}))
(check "encode array" "[1,2]" (j/encode @[1 2]))
(check "encode empty object" "{}" (j/encode @{}))
(check "encode empty array" "[]" (j/encode @[]))
(check "encode null" "null" (j/encode nil))
(check "encode bool" "true" (j/encode true))
(check "encode string escape" "\"a\\nb\"" (j/encode "a\nb"))

# Round trip: what was encoded must decode back to the same value.
(check "round trip"
  @{"a" @[1 2] "b" "x"}
  (j/decode (j/encode {"a" @[1 2] "b" "x"})))

(print)
(if (> failures 0)
  (do (printf "%d JSON assertion(s) failed" failures) (os/exit 1))
  (print "OK the JSON reader builds real structure and refuses malformed input"))
