# Tests for the CSS class reader.
#
# Every case below is a bug the port actually had, or a shape the real
# stylesheet carries. The reader is shared by checks 11b and 11d, so a mistake
# here makes two checks agree on the wrong answer — which is worse than one check
# failing, because the gate stays green.

(import ../lib/css :prefix "c/")

(var failures 0)

(defn check [name want got]
  (unless (deep= (sort want) (sort got))
    (++ failures)
    (printf "\nFAIL %s\n  want: %p\n  got:  %p" name want got)))

(defn classes [css] (sort (keys (c/css-classes css))))

# ---- plain selectors -----------------------------------------------------

(check "single class" @["a"] (classes ".a{color:red}"))
(check "descendant" @["a" "b"] (classes ".a .b{color:red}"))
(check "selector list" @["a" "b"] (classes ".a, .b{color:red}"))

# ---- escaping ------------------------------------------------------------
#
# Tailwind escapes `:` as `\:` and `/` as `\/` in the selector. A reader that
# split on the escape would report `hover` instead of `hover:bg-x`, and every
# variant class would look missing.

(check "variant colon" @["hover:bg-x"] (classes ".hover\\:bg-x{}"))
(check "slash fraction" @["w-1/2"] (classes ".w-1\\/2{}"))

# A pseudo-class is not part of the class name: `.border:hover` is `border`.
(check "pseudo-class is not the name" @["border"] (classes ".border:hover{}"))

# `p-2.5` is a real Tailwind spacing step. The dot inside the *name* is escaped
# in the selector, so the escape must be reversed into the name — the class is
# `p-2.5`, not `p-2` with the `.5` dropped.
(check "escaped dot in name" @["p-2.5"] (classes ".p-2\\.5{}"))

# ---- comments ------------------------------------------------------------
#
# A comment body may contain braces. If it is not stripped first, the selector
# scan reads `.fake` out of it and the check believes a rule exists.

(check "comment is not a selector" @["real"] (classes "/* .fake{} */ .real{}"))

# ---- nesting -------------------------------------------------------------
#
# Tailwind nests variant rules inside `@media (hover: hover)` and utility rules
# inside `@layer utilities`. A scanner that skips a whole declaration block after
# each `{` loses every rule inside, which is exactly how `.mx-auto` and
# `.hover\:bg-x` once vanished from a stylesheet that defines them.

(check "rule inside @media" @["a" "b"]
  (classes "@media (hover:hover){.a{} .b{}}"))
(check "rule inside @layer" @["a" "b"]
  (classes "@layer utilities{.a{} .b{}}"))
(check "two levels deep" @["a" "b"]
  (classes "@media screen{@layer utilities{.a{} .b{}}}"))

# ---- the shapes the real stylesheet carries ------------------------------
#
# Taken from `dist/assets/*.css` in this repo. If the reader regresses on any of
# these, check 11b starts reporting a correct stylesheet as missing rules.

(check "real hover variant" @["hover:bg-accent-hover"]
  (classes ".hover\\:bg-accent-hover:hover{}"))
(check "real responsive variant" @["lg:w-64"]
  (classes "@media (width >= 64rem){.lg\\:w-64{}}"))
(check "preflight has no class" @[]
  (classes "*, ::before, ::after{box-sizing:border-box}"))

# ---- verdict -------------------------------------------------------------

(if (> failures 0)
  (do (printf "\n%d failure(s)" failures) (os/exit 1))
  (print "OK the CSS reader unescapes, ignores comments, and walks every nesting level"))
