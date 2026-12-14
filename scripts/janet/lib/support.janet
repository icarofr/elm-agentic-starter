# Shared plumbing for the gate's checks.
#
# Every check speaks the same small protocol: walk the tree, decide, print
# `OK <the claim>` or one `FAIL <the problem>` per problem, and exit 0 or 1.
# `verify.sh` parses exactly that, so the protocol lives here once rather than
# being re-remembered in each port.

(def root
  "The repo root a check operates on.

  **`os/cwd`, when the working directory looks like a checkout.** The first
  version resolved this from the *file's* location — `scripts/janet/lib/` minus
  four segments — which is stable no matter where you invoke it, and also means a
  script run from a copy of the tree still reads the original. That is exactly
  what the self-test does: it copies the tree, mutates the copy, and runs
  `verify.janet` inside it. Every check then answered about the untouched
  original, so every mutation reported that the gate stayed GREEN and the
  harness was measuring nothing at all.

  A directory with `elm.json` and `review/rule-registry.json` is a checkout, so
  it wins. Invoking a check from somewhere unrelated still works: there is no
  checkout in sight, and the file-derived root is used instead."
  (do
    (def relative-root
      (do
        (def here (os/realpath (dyn :current-file)))
        # scripts/janet/lib/support.janet: drop the file, then lib, janet, scripts.
        (def parts (string/split "/" here))
        (string/join (slice parts 0 (- (length parts) 4)) "/")))
    (def cwd (os/cwd))
    (if (and (os/stat (string cwd "/elm.json"))
             (os/stat (string cwd "/review/rule-registry.json")))
      cwd
      relative-root)))

(defn slurp [path]
  (with [f (file/open path :r)]
    (file/read f :all)))

(defn slurp-maybe [path]
  (if (os/stat path) (slurp path) nil))

(defn exists? [path]
  (not (nil? (os/stat path))))

(defn join [& parts]
  (string/join parts "/"))

(defn abs [relative]
  (join root relative))

# ---- the verdict protocol ------------------------------------------------

(var problem-count 0)

(defn fail [msg]
  (++ problem-count)
  (print "FAIL " msg))

(defn ok [msg]
  (print "OK " msg))

(defn finish
  "Print the verdict and return the exit status. `success` is what to say when
  nothing failed; it is required because a check that prints a bare OK has not
  said which claim it verified."
  [success]
  (if (> problem-count 0)
    (os/exit 1)
    (do (ok success) (os/exit 0))))

# ---- small text helpers -------------------------------------------------

(defn count-of
  "Count non-overlapping occurrences of a literal `needle`."
  [needle text]
  (var total 0)
  (var from 0)
  (var at (string/find needle text))
  (while at
    (++ total)
    (set from (+ at (length needle)))
    (set at (string/find needle text from)))
  total)

(defn quoted-atoms
  "Every `\"...\"` literal in `text`, in order. Empty quotes yield no entry, so
  a caller counting list entries is not off by the empty ones."
  [text]
  (def out @[])
  (var from 0)
  (while true
    (def open-at (string/find "\"" text from))
    (if (not open-at) (break))
    (def close-at (string/find "\"" text (+ open-at 1)))
    (if (not close-at) (break))
    (def value (string/slice text (+ open-at 1) close-at))
    (when (> (length value) 0) (array/push out value))
    (set from (+ close-at 1)))
  out)

(defn reverse
  "The bytes of `text` in reverse order. `string/reverse` is not in Janet core."
  [text]
  (def bytes (string/bytes text))
  (def out @"")
  (var i (- (length bytes) 1))
  (while (>= i 0)
    (buffer/push-byte out (in bytes i))
    (-- i))
  (string out))

# ---- formatting ---------------------------------------------------------

(defn group-digits
  "`8933` -> `8,933`, matching the Python checks' `{:,}` so the verdict text an
  agent or a doc has seen before stayed unchanged through the port."
  [n]
  (def text (string (math/floor n)))
  (defn go [s]
    (if (<= (length s) 3)
      s
      (string (go (string/slice s 0 (- (length s) 3)))
              "," (string/slice s (- (length s) 3)))))
  (if (string/has-prefix? "-" text)
    (string "-" (go (string/slice text 1)))
    (go text)))

# ---- filesystem walking -------------------------------------------------

(def default-skip
  @{"node_modules" true "elm-stuff" true "dist" true ".git" true
    ".elm-pages" true "gen" true ".netlify" true})

(defn walk
  "Relative paths of every regular file under `dir`, skipping build directories.
  Relative to `dir`, with no leading `./`."
  [dir &opt skip]
  (default skip default-skip)
  (def out @[])
  (defn visit [current relative]
    (each entry (os/dir current)
      (def child-rel (if (empty? relative) entry (join relative entry)))
      (def child-abs (join current entry))
      (def mode (os/stat child-abs :mode))
      (cond
        (= mode :directory)
          (unless (in skip entry) (visit child-abs child-rel))
        (= mode :file)
          (array/push out child-rel)
        nil)))
  (visit (abs dir) "")
  (sort out))

(defn in-set?
  "Whether `x` is one of `coll`. Arrays are lists here; `in` on an array is an
  index lookup, which silently answers `nil` for a string key."
  [x coll]
  (not (nil? (find |(= x $) coll))))

(defn glob-suffix
  "Relative paths under `dir` ending in `suffix`."
  [dir suffix]
  (filter |(string/has-suffix? suffix $) (walk dir)))
