#!/usr/bin/env janet
# Gate self-verification.
#
# Nineteen checks, numbered 0-18. Each one exists because something ordinary got
# past the gate without it.
#
# **This header deliberately does not reproduce the list.** `docs/GATE.md` is the
# authoritative one, a row per check with the failure it prevents, and check 14
# keeps its pointers resolving. A second copy here is a cache: the shell version
# claimed "Ten checks", listed twelve, and nineteen actually ran before anyone
# noticed. The stage names printed below are the index.
#
# Exit codes: 0 pass, 1 failure.

(import ./janet/lib/support :prefix "s/")
(import ./janet/lib/json :prefix "j/")

# ---- output ---------------------------------------------------------------

(var failures 0)

(defn note [text]
  (print "")
  (print (string "\e[1m" text "\e[0m")))

(defn ok [text]
  (print (string "  \e[32mPASS\e[0m " text)))

(defn bad [text]
  (print (string "  \e[31mFAIL\e[0m " text))
  (set failures 1))

(defn detail [line]
  (when (> (length line) 0)
    (print (string "    " line))))

# ---- process helpers ------------------------------------------------------

(defn run
  "Run `argv` from the repo root; return [exit-code stdout stderr]."
  [argv]
  (def handle (os/spawn argv :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (def err (:read (get handle :err) :all))
  (def code (:wait handle))
  [code (or out "") (or err "")])

(defn run-in
  "Run `argv` in directory `dir`. Janet's `os/spawn` has no cwd option, so the
  directory change is part of the command."
  [dir argv]
  (def quoted (string/join (map |(string "'" (string/replace-all "'" "'\\''" $) "'") argv) " "))
  (run ["sh" "-c" (string "cd '" dir "' && exec " quoted)]))

(defn write-log
  [path text]
  (with [handle (file/open path :w)] (file/write handle text)))

(defn head-lines
  "The first `n` lines of `text`, each prefixed by four spaces."
  [text n]
  (each line (slice (string/split "\n" text) 0 (min n (length (string/split "\n" text))))
    (detail line)))

(defn rm-rf
  "Remove `path` and everything under it. Janet's `os/rm` refuses a non-empty
  directory, so a leftover sandbox from an interrupted run would abort the next
  one."
  [path]
  (when (os/stat path)
    (os/execute ["rm" "-rf" path] :p)))

# ---- manifest helpers -----------------------------------------------------

(defn slurp-json
  "Decoded JSON from `path`, or nil."
  [path]
  (def text (s/slurp-maybe path))
  (if text (try (j/decode text) ([_] nil)) nil))

(defn get-or [table key fallback]
  (def value (get table key))
  (if (nil? value) fallback value))

(defn sorted-keys [table]
  (sort (keys table)))

(defn required-rule-ids
  "The quoted ids in the `requiredRuleIds` binding of `ReviewConfig.elm`.

  **The binding, not the first mention.** The module line is
  `module ReviewConfig exposing (config, requiredRuleIds)`, so a plain search for
  `requiredRuleIds` lands there and the next `]` is `ignoredDirectories`' — the
  function returned four directory names as if they were rule ids, and check 2
  then asked elm-review to run rules called `src/Api`, `.elm-pages`, `gen` and
  `.elm-tailwind`. Anchoring on `requiredRuleIds =` is what makes the range the
  list the shell version's `awk '/^requiredRuleIds/,/^\\]/'` actually read."
  []
  (def source (or (s/slurp-maybe "review/src/ReviewConfig.elm") ""))
  (def at (string/find "requiredRuleIds =" source))
  (unless at @[])
  (def open-at (string/find "[" source at))
  (unless open-at @[])
  (def close (string/find "]" source open-at))
  (def block (string/slice source open-at (or close (length source))))
  (s/quoted-atoms block))

# ===========================================================================
# 0. generate the framework's entry point
# ===========================================================================
#
# **A fresh clone used to fail check 1, falsely.** `.elm-pages/` is gitignored
# and `elm.json` lists it as a source directory, so `NoUnused.Modules` read
# `app/Route/**` as never used on a tree that had not built. The gate passed in a
# warm copy and failed in CI. `gen` writes the same modules `build` does, in about
# a second, so the gate materialises them before judging anything.
(defn check-0 []
  (note "0. The framework's generated code exists")

  (def [code out err] (run ["npx" "--yes" "elm-pages" "gen"]))
  (if (and (= code 0) (s/exists? ".elm-pages/Main.elm"))
    (ok "elm-pages gen produced .elm-pages/Main.elm")
    (do
      (bad "elm-pages gen did not produce .elm-pages/Main.elm (see .verify-gen.log)")
      (write-log ".verify-gen.log" (string out err))
      (head-lines (string out err) 12)))
  (when (s/exists? ".verify-gen.log") (os/rm ".verify-gen.log"))

  # **The typed Tailwind API is generated code too.** On a fresh clone `import
  # Tailwind` is MODULE NOT FOUND, and checks 1, 3, 4, 10 and 11b all fail for a
  # reason unrelated to the code under test. Order matters: `gen` writes both the
  # module and the safelist Tailwind consumes, so it precedes every compile.
  (def [tw-code tw-out tw-err] (run ["npx" "--yes" "elm-tailwind-classes" "gen"]))
  (if (and (= tw-code 0) (s/exists? ".elm-tailwind/Tailwind.elm"))
    (ok "elm-tailwind-classes gen produced .elm-tailwind/Tailwind.elm")
    (do
      (bad "elm-tailwind-classes gen did not produce .elm-tailwind/Tailwind.elm (see .verify-tw.log)")
      (write-log ".verify-tw.log" (string tw-out tw-err))
      (head-lines (string tw-out tw-err) 12)))
  (when (s/exists? ".verify-tw.log") (os/rm ".verify-tw.log"))

  # The canary project imports the same generated API, because one violation is a
  # *computed* class. It is a separate elm.json, so it needs its own copy.
  (def [cp-code _ _] (run ["sh" "-c"
                           "mkdir -p canary/.elm-tailwind && cp -R .elm-tailwind/. canary/.elm-tailwind/"]))
  (if (and (= cp-code 0) (s/exists? "canary/.elm-tailwind/Tailwind.elm"))
    (ok "the canary project has the generated Tailwind API")
    (bad "the canary project has no .elm-tailwind/Tailwind.elm, so check 3 cannot compile it")))

# ===========================================================================
# 1. the real app passes too
# ===========================================================================
#
# Checks 3 and 4 prove the rules *fire* on deliberately-bad files in `canary/`.
# That is a statement about the rules, not about the product. Every earlier
# version ran `elm-review` only inside `canary/`, so a raw style in `src/` passed
# with exit 0.
#
# **The verdict is taken from the JSON report, never from the exit code.**
# `elm-review suppress` exits 0 while the violations still exist, and the JSON
# report does not honour suppressions.
#
# **The message, not only the count.** A rollup says which rule fired; it does
# not say what it saw, so a self-test row could only pin the rule name — which
# the same rule prints for a *different* finding.
(defn check-1 []
  (note "1. The application itself passes every rule")

  (def report-path ".verify-app-report.json")
  (def [code out _] (run ["npx" "--yes" "elm-review" "--config" "review" "--report" "json"]))
  (write-log report-path out)
  (def report (try (j/decode out) ([e] nil)))
  (when (not report)
    (bad (string "could not parse application review report: " code)))

  (when report
    (def by-rule @{})
    (each entry (get-or report "errors" @[])
      (each err (get-or entry "errors" @[])
        (def rule (get-or err "rule" "?"))
        (put by-rule rule (inc (get-or by-rule rule 0)))))
    (if (= (length by-rule) 0)
      (ok "application code passes every rule")
      (each rule (sort (keys by-rule))
        (bad (string rule " reports " (get by-rule rule) " finding(s) in src/ or app/"))
        (each entry (get-or report "errors" @[])
          (each err (get-or entry "errors" @[])
            (when (= (get-or err "rule" "?") rule)
              (detail (string (last (string/split "/" (get-or entry "path" "")))
                              ": " (get-or err "message" "")))))))))
  (when (s/exists? report-path) (os/rm report-path)))

# ===========================================================================
# 2. the registry is complete and every rule is registered
# ===========================================================================
#
# The gate used to hold THREE hand-maintained lists that had to agree. Adding a
# rule meant editing all three, and forgetting one left a rule registered but
# never observed firing. Now there is one registry.
(defn registry-problems
  [root]
  (def problems @[])
  (def registry (slurp-json (string root "/review/rule-registry.json")))
  (unless registry
    (array/push problems (string "could not read " root "/review/rule-registry.json"))
    (break problems))
  (def rules (get-or registry "rules" @[]))

  # (a) every rule module on disk is registered, and vice versa.
  (def on-disk @[])
  (when (os/stat (string root "/review/src/Factory"))
    (each name (os/dir (string root "/review/src/Factory"))
      (when (and (string/has-suffix? ".elm" name) (not= name "Types.elm"))
        (array/push on-disk (string "Factory." (string/slice name 0 (- (length name) 4)))))))
  (def registered (map |(get $ "module") rules))
  (each m (sort on-disk)
    (unless (s/in-set? m registered)
      (array/push problems (string m " exists in review/src/Factory but is NOT in "
                                 "rule-registry.json — a rule with no canary never "
                                 "proves it fires"))))
  (each m (sort registered)
    (unless (s/in-set? m on-disk)
      (array/push problems (string m " is registered but there is no such rule module"))))

  # (b) every registered rule is in config + requiredRuleIds.
  (def config (or (s/slurp-maybe (string root "/review/src/ReviewConfig.elm")) ""))
  (each rule rules
    (unless (string/find (string (get rule "module") ".rule") config)
      (array/push problems (string (get rule "id") " is registered but not added to "
                                 "ReviewConfig.config")))
    (unless (string/find (string "\"" (get rule "id") "\"") config)
      (array/push problems (string (get rule "id") " is registered but missing from "
                                 "requiredRuleIds"))))

  # (c) every canary and falsePositive file exists.
  (each rule rules
    (def canaries (get-or rule "canaries" @[]))
    (when (= (length canaries) 0)
      (array/push problems (string (get rule "id") " has NO canary — it cannot be shown to fire")))
    (each c canaries
      (unless (os/stat (string root "/canary/" c))
        (array/push problems (string (get rule "id") " names canary " c
                                   ", which does not exist"))))
    (each f (get-or rule "falsePositive" @[])
      (unless (os/stat (string root "/canary/" f))
        (array/push problems (string (get rule "id") " names falsePositive " f
                                   ", which does not exist")))))
  problems)

(defn check-2 []
  (note "2. The rule registry is complete and every rule is registered")

  (def problems (registry-problems (s/abs "")))
  (if (> (length problems) 0)
    (each problem problems (bad problem))
    (do
      (def registry (slurp-json "review/rule-registry.json"))
      (ok (string (length (get-or registry "rules" @[]))
                  " rules are registered, and a canary exists for each"))))

  # Registration is proven by asking elm-review, which reads the *compiled* config.
  #
  # **One invocation, not one per rule.** The loop used to spawn `elm-review` once
  # per registered rule — 12 processes, 4.3s of a 19s gate. `--rules` accepts a
  # comma-separated list and reports an unknown name *by name*, so the precision
  # survives at a twelfth of the cost. Measured: 12 spawns 4.3s, one spawn 0.36s.
  (def required (required-rule-ids))
  (def rule-list (string/join required ","))
  (def [_ filter-out _] (run ["npx" "--yes" "elm-review" "--config" "review"
                              "--rules" rule-list]))
  (cond
    (string/find "UNKNOWN FILTERED RULE" filter-out)
      # The report names each unknown rule as a bullet at column 0 —
      # `- Factory.Bogus. Did you mean:` — and lists suggestions as indented
      # bullets below it. Reading the indented ones reported the *suggestions* as
      # the missing rules, which is exactly backwards.
      (each line (string/split "\n" filter-out)
        (when (string/has-prefix? "- " line)
          (def rest (string/slice line 2))
          (def cut (string/find " Did you mean" rest))
          (def name (if cut (string/slice rest 0 cut) rest))
          (bad (string "manifest lists a rule that is NOT registered in "
                       "ReviewConfig.config: " name " — register it, or remove it "
                       "from requiredRuleIds"))))
    (string/find "CONFIGURATION COMPILATION ERROR" filter-out)
      (bad "review config failed to compile")
    (ok (string (length required) " rules are registered"))))

# ===========================================================================
# 3. every canary fires its own rule, and none false-positives
# ===========================================================================
(defn check-3 []
  (note "3. Every canary fires its own rule, and none false-positives")

  (def json-path "canary/review-report.json")
  (def [code out _] (run-in "canary" ["npx" "--yes" "elm-review"
                                      "--config" (string (s/abs "") "/review")
                                      "--report" "json"]))
  (write-log json-path out)
  (if (= code 0)
    (bad "canary passed review — the rules no longer catch the violations")
    (ok "canary fails review, as it must"))

  (def report (try (j/decode out) ([_] nil)))
  (def registry (slurp-json "review/rule-registry.json"))
  (when (and report registry)
    (def by-file @{})
    (each entry (get-or report "errors" @[])
      (def path (get-or entry "path" ""))
      (def set (get-or by-file path @{}))
      (each err (get-or entry "errors" @[])
        (put set (get-or err "rule" "?") true))
      (put by-file path set))

    (each rule (get-or registry "rules" @[])
      (def id (get-or rule "id" "?"))
      (each path (get-or rule "canaries" @[])
        (def seen (sort (keys (get-or by-file path @{}))))
        (if (get (get-or by-file path @{}) id)
          (ok (string id " fires on " path))
          (bad (string id " did NOT fire on " path " (saw: " (string/join seen ", ") ")"))))
      (each path (get-or rule "falsePositive" @[])
        (def factory (filter |(string/has-prefix? "Factory." $)
                             (keys (get-or by-file path @{}))))
        (if (> (length factory) 0)
          (bad (string path " reports " (string/join (sort factory) ", ")
                       " — false positive"))
          (ok (string path " is clean of factory errors (" id ")"))))
      (each path (get-or rule "knownLimit" @[])
        (if (get (get-or by-file path @{}) id)
          (bad (string id " fired on " path ", which is a recorded knownLimit — the "
                       "limitation is documented as accepted; either the rule got "
                       "stronger (move the case to canaries) or this registry is stale"))
          (ok (string id " does not fire on " path " (recorded limit)")))))
  (when (s/exists? json-path) (os/rm json-path))))

# ===========================================================================
# 4. removing any registered rule breaks the build, for its own reason
# ===========================================================================
#
# Assert the failure names the rule's own violation. A check that only asks "did
# review fail?" passes on unrelated noise.
#
# **The removals are independent and were run in series.** Measured on 10 cores:
# 12 in series 5.5s, 12 in parallel 1.35s.
#
# **The copy of `canary/` must exclude `elm-stuff`, or the removal is invisible.**
# `elm-review` memoises per-rule results and the compiled config there, both keyed
# to a config this check has just changed; without the exclusion every rule looked
# like it "still fired after being removed".
(defn check-4 []
  (note "4. Removing any registered rule breaks the build, for its own reason")

  (def registry (slurp-json "review/rule-registry.json"))
  (unless registry
    (bad "could not read review/rule-registry.json")
    (break nil))
  (def plan @[])
  (each rule (get-or registry "rules" @[])
    (def canaries (get-or rule "canaries" @[]))
    (when (> (length canaries) 0)
      (array/push plan [(get rule "module") (get canaries 0) (get rule "id")])))

  (def root (s/abs ""))
  (def results-dir ".verify-removal")
  (rm-rf results-dir)
  (os/mkdir results-dir)

  # Prepare one sandbox per rule: a copy of `review/` with the rule removed, and a
  # copy of `canary/`. Preparation is sequential because it is file copying; the
  # elm-review spawns that follow are what parallelise.
  (def jobs @[])
  (each [module canary id] plan
    (def tmp (string root "/.verify-tmp-" id))
    (rm-rf tmp)
    (os/mkdir tmp)
    (os/execute ["cp" "-R" (string root "/review") (string tmp "/review")] :p)
    (os/mkdir (string tmp "/canary"))
    # **Exclude elm-review's cache and nothing else.**
    #
    # `elm-stuff/generated-code/jfmengels/elm-review` holds per-rule findings and
    # the *compiled* config, both keyed to a config this check has just changed:
    # share it and every rule "still fires after being removed", because the cache
    # answers for the rule that no longer exists. Measured on `Factory.NoComment`:
    # 1 finding with the cache, 0 without — the removal was invisible.
    #
    # `elm-stuff/0.19.x` is Elm's own compiled package set. It does *not* depend
    # on the config, and rebuilding it is the whole cost of this check: 12
    # sandboxes × 1.7s. Sharing it takes a removal from 1.93s to 0.26s, and the
    # verdict is identical because the only input that changed — the config — is
    # outside it. The shell version excluded all of `elm-stuff` and paid 21s for
    # it; excluding the one subdirectory that carries config-derived state is
    # both correct and 7× cheaper.
    (os/execute ["rsync" "-a"
                 "--exclude" "elm-stuff/generated-code/jfmengels/elm-review"
                 (string root "/canary/") (string tmp "/canary/")] :p)
    # Delete the rule from the copied config, both the entry and the import.
    #
    # **Explicit calls, not `->`.** `string/replace-all` takes `(patt subst str)`;
    # threading `src` into the first slot makes the whole file the *pattern* and
    # the literal the replacement — `string/replace-all` then threw "expected
    # non-empty pattern" on the empty haystack, and every removal failed for a
    # reason unrelated to the rule.
    (def config-path (string tmp "/review/src/ReviewConfig.elm"))
    (def src (s/slurp config-path))
    (def entry (string "        , " module ".rule\n"))
    (def import-line (string "import " module "\n"))
    (def stripped (string/replace-all import-line ""
                                      (string/replace-all entry "" src)))
    (with [handle (file/open config-path :w)] (file/write handle stripped))
    (array/push jobs [id canary module tmp]))

  # Spawn every elm-review at once and let each write its report to a file.
  #
  # **Files, not a pipe we read later.** The child writes the JSON report, and a
  # pipe nobody drains fills its kernel buffer and blocks the child forever. A
  # redirect keeps the parallelism and makes each worker's report inspectable.
  #
  # **`--compiler` is not optional here.** These runs happen in a temp directory,
  # so `node_modules/.bin` is not on `PATH` and elm-review answers `ELM NOT FOUND`
  # as its *only* error. That report carries no findings and no canary path, so
  # reading it as "the rule stopped firing" made every removal pass — check 4 was
  # green because it could not compile at all, which it could not distinguish
  # from a rule that had been silenced.
  (def elm-bin (string root "/node_modules/.bin/elm"))
  (def review-bin (string root "/node_modules/.bin/elm-review"))
  (def cap 8)
  (def handles @[])
  (each [id canary module tmp] jobs
    (when (>= (length handles) cap)
      (def done-handle (array/pop handles))
      (:wait done-handle))
    (array/push handles
                (os/spawn ["sh" "-c"
                           (string "cd '" tmp "/canary' && exec '" review-bin "' "
                                  "--compiler '" elm-bin "' "
                                  "--config '" tmp "/review' --report json "
                                  "> '" tmp "/report.json' 2> '" tmp "/report.err'")]
                          :p)))
  (each handle handles (:wait handle))

  # Collect from the reports the workers already produced. Nothing is re-run: the
  # verdict a removal reports is the verdict its own run reached.
  (each [id canary module tmp] jobs
    (def out (or (s/slurp-maybe (string tmp "/report.json")) ""))
    (def found
      (try
        (do
          (def report (j/decode out))
          # **A report that is not a review report is not a MISS.** `ELM NOT
          # FOUND`, a config that will not compile, a tree elm-review declined to
          # read — each answers a different question, and reading any of them as
          # "the rule stopped firing" is the vacuous pass this check exists to
          # prevent.
          (if (not= (get-or report "type" "") "review-errors")
            (string "ERROR: " (get-or report "title" "not a review report"))
            (do
              (var hit false)
              (var seen-canary false)
              (each entry (get-or report "errors" @[])
                (when (= (get-or entry "path" "") canary)
                  (set seen-canary true)
                  (each err (get-or entry "errors" @[])
                    (when (= (get-or err "rule" "") id) (set hit true)))))
              (cond
                hit "HIT"
                seen-canary "MISS"
                # The canary was never visited, so silence says nothing about
                # this rule — the run judged some other set of files.
                "UNSEEN"))))
        ([e] (string "PARSE: " e))))
    (cond
      (= found "HIT")
        (bad (string id " still fired after removing " module " — the rule removal did nothing"))
      (= found "MISS")
        (ok (string "removing " module " silences " id " on " canary))
      (= found "UNSEEN")
        (bad (string "removal of " module " never reviewed " canary
                     " — its verdict would mean nothing"))
      (bad (string "could not evaluate removal of " module ": " found)))
    (rm-rf tmp))
  (rm-rf results-dir))

# ===========================================================================
# 5. declared UI, and no ignored application directory
# ===========================================================================
(defn check-5 []
  (note "5. Declared UI, and no ignored application directory")

  (def elm (slurp-json "elm.json"))
  (def decl (slurp-json "review/rendered-types.json"))
  (unless (and elm decl)
    (bad "could not read manifests")
    (break nil))

  (def direct (get-or (get-or elm "dependencies" @{}) "direct" @{}))
  (def sources (get-or elm "source-directories" @[]))

  # "Installed" is not just elm.json direct dependencies: indirect and
  # test-dependencies are real packages, and `review/elm.json` is a separate
  # project whose packages appear in no other manifest. A triage check that saw
  # only `direct` could not notice a phantom entry.
  (def installed @{})
  (each source-manifest [elm (slurp-json "review/elm.json")]
    (when source-manifest
      (each key ["dependencies" "test-dependencies"]
        (def section (get-or source-manifest key @{}))
        (each bucket ["direct" "indirect"]
          (eachp [name _] (get-or section bucket @{}) (put installed name true))))))

  (def problems @[])
  (defn problem [msg] (array/push problems msg))

  # ---- ignored-directory guard ----
  (def generated @{})
  (each name (get-or decl "generatedOutput" @[]) (put generated name true))

  (def config-src (or (s/slurp-maybe "review/src/ReviewConfig.elm") ""))
  (def ignored-at (string/find "ignoredDirectories" config-src))
  (var ignored @[])
  (when ignored-at
    (def eq (string/find "=" config-src ignored-at))
    (def open-at (if eq (string/find "[" config-src eq) nil))
    (def close-at (if open-at (string/find "]" config-src open-at) nil))
    (when (and open-at close-at)
      (def block (string/slice config-src (+ open-at 1) close-at))
      (each name (s/quoted-atoms block) (array/push ignored name))))
  (when (not ignored-at)
    (problem "could not find ignoredDirectories in ReviewConfig.elm"))

  # A binding is not the only way to silence a directory:
  # `Rule.ignoreErrorsForFiles` skips individual files, and an inline
  # `ignoreErrorsForDirectories [ "src/Page" ]` never touches the binding. Both
  # are refused outright: the one declared list is the single place silencing may
  # be expressed.
  (when (string/find "ignoreErrorsForFiles" config-src)
    (problem "ReviewConfig.elm uses Rule.ignoreErrorsForFiles — per-file silencing "
             "is not reviewable; fix the code or widen `ignoredDirectories` with a reason"))

  (def visits (s/count-of "ignoreErrorsForDirectories" config-src))
  (when (not= visits 1)
    (problem "ReviewConfig.elm must call Rule.ignoreErrorsForDirectories exactly "
             "once, on the `ignoredDirectories` binding — silencing must go through "
             "the single declared list so the guard can see it"))

  (defn inside-source? [literal]
    (var inside false)
    (each s sources
      (def root (string/trimr s "/"))
      (when (or (= literal root)
                (string/has-prefix? (string root "/") literal))
        (set inside true)))
    inside)

  # Any other string literal naming a source directory is a silencing attempt that
  # bypasses the binding.
  (def literals @{})
  (each name (s/quoted-atoms config-src) (put literals name true))
  (each name (sort (keys literals))
    (unless (get generated name)
      (when (inside-source? name)
        (problem (string "ReviewConfig.elm names `" name "`, which is inside a "
                         "source directory — application code may only be silenced "
                         "by a `generatedOutput` entry")))))

  (each d ignored
    (unless (get generated d)
      (when (inside-source? d)
        (problem (string "ignoredDirectories entry `" d "` is inside a source "
                         "directory and is not in generatedOutput — this silences "
                         "the rules on application code")))))

  # ---- rendered-type declarations ----
  (def rendering-packages (get-or decl "renderingPackages" @{}))
  (def declared-pkgs @{})
  (each key ["ui" "svg" "html"]
    (each pkg (get-or decl key @[]) (put declared-pkgs pkg true)))
  (def triaged (get-or decl "nonRendering" @[]))

  (eachp [pkg _] direct
    (def expects (get rendering-packages pkg))
    (when (and (not (nil? expects)) (not (get declared-pkgs pkg)))
      (problem (string pkg " declares " expects " but is not in rendered-types.json"))))

  # Every *direct* dependency must be triaged somewhere: as a renderer, or in an
  # explicit `nonRendering` list. Indirect dependencies are excluded: a package
  # you cannot import cannot be called from a view.
  (eachp [pkg _] direct
    (unless (or (get declared-pkgs pkg)
                (s/in-set? pkg triaged)
                (get rendering-packages pkg))
      (problem (string pkg " is a direct dependency but is not triaged: add it to "
                         "renderingPackages with its rendered type, or to "
                         "nonRendering if it cannot render"))))

  # The reverse: no phantom declarations.
  (def declared-or-rendering @{})
  (eachp [pkg _] declared-pkgs (put declared-or-rendering pkg true))
  (eachp [pkg _] rendering-packages (put declared-or-rendering pkg true))
  (each pkg (sorted-keys declared-or-rendering)
    (unless (get installed pkg)
      (problem (string pkg " is declared in rendered-types.json but is NOT "
                         "installed — a phantom renderer declaration protects "
                         "nothing. Install it, or remove the declaration"))))
  (each pkg triaged
    (unless (get installed pkg)
      (problem (string pkg " is in nonRendering but is NOT installed — remove the "
                         "stale triage entry"))))

  # A package cannot be both a renderer and non-rendering.
  (each pkg (sorted-keys declared-or-rendering)
    (when (s/in-set? pkg triaged)
      (problem (string pkg " is listed in nonRendering AND as a renderer — one of "
                         "the two entries is wrong, and either way the file "
                         "contradicts itself"))))

  # Rendered type names must be producible.
  (def uninstallable @{"Html" "elm/html" "Attribute" "elm/html"
                       "Svg" "elm/svg" "Element" "mdgriffith/elm-ui"})
  (each name (get-or decl "renderedTypes" @[])
    (def owner (get uninstallable name))
    (when (and owner (not (get installed owner)))
      (problem (string "renderedTypes names `" name "`, but its package `" owner
                       "` is not installed — the classifier would special-case a "
                       "type nothing can produce"))))

  # The JSON must agree with the compiled Set in the rule.
  (def types-src (or (s/slurp-maybe "review/src/Factory/Types.elm") ""))
  (def marker (string/find "foreignRenderTypeNames" types-src))
  (if (not marker)
    (problem "could not find foreignRenderTypeNames in Types.elm")
    (do
      (def open-at (string/find "[" types-src marker))
      (def close-at (if open-at (string/find "]" types-src open-at) nil))
      (if (not (and open-at close-at))
        (problem "could not find foreignRenderTypeNames in Types.elm")
        (do
          (def in-source @{})
          (each name (s/quoted-atoms (string/slice types-src (+ open-at 1) close-at))
            (put in-source name true))
          (def in-json @{})
          (each name (get-or decl "renderedTypes" @[]) (put in-json name true))
          (def source-only (filter |(not (get in-json $)) (sorted-keys in-source)))
          (def json-only (filter |(not (get in-source $)) (sorted-keys in-json)))
          (when (or (> (length source-only) 0) (> (length json-only) 0))
            (problem (string "foreignRenderTypeNames differs from rendered-types.json: "
                             "source-only=[" (string/join source-only ", ") "] json-only=["
                             (string/join json-only ", ") "]")))))))

  (if (> (length problems) 0)
    (each problem* problems (bad problem*))
    (ok "rendered types triaged, and no application directory is ignored")))

# ===========================================================================
# 6. metadata assets resolve
# ===========================================================================
#
# The starter pointed `og:image` at a file `public/` did not have. Nothing failed:
# elm-pages does not resolve these paths and the 404 is only visible to a crawler.
(defn check-6 []
  (note "6. Metadata asset paths resolve")

  (def problems @[])
  (each path (s/glob-suffix "app" ".elm")
    (def src (s/slurp (s/join "app" path)))
    # Every `[ "a", "b" ] |> UrlPath.join` path, in order.
    (var from 0)
    (while true
      (def at (string/find "|> UrlPath.join" src from))
      (if (not at) (break))
      (set from (+ at 1))
      # Walk back to the `[` that opens this list.
      (def open-at (string/find "[" (string/reverse (string/slice src 0 at))))
      (when open-at
        (def start (- at open-at 1))
        # The list body up to `]`.
        (def close-at (string/find "]" src start))
        (when close-at
          (def body (string/slice src (+ start 1) close-at))
          (def parts (s/quoted-atoms body))
          (def rel (string/join (filter |(> (length $) 0) parts) "/"))
          (when (and (> (length rel) 0) (not (os/stat (string "public/" rel))))
            (array/push problems (string path ": references public/" rel
                                       ", which does not exist")))))))

  (if (> (length problems) 0)
    (each problem problems (bad problem))
    (ok "every UrlPath asset reference exists in public/")))

# ===========================================================================
# 7. the app actually builds
# ===========================================================================
#
# **This is the hole that made every other check a lie.** Every earlier version
# linted, formatted and unit-tested — none of which type-checks the *program*.
# `app/Shared.elm` had a wrong `shell` type and `npm run verify` printed "All
# checks passed" while `elm-pages build` failed with two type errors.
(defn check-7 []
  (note "7. The application builds")

  (def [code out err] (run ["npx" "--yes" "elm-pages" "build"]))
  (if (= code 0)
    (ok "elm-pages build succeeded")
    (do
      (bad "elm-pages build failed — src/app do not compile together (see .verify-build.log)")
      (write-log ".verify-build.log" (string out err))
      (var shown 0)
      (each line (string/split "\n" (string out err))
        (when (and (< shown 5)
                   (or (string/has-prefix? "-- " line)
                       (string/find "TYPE MISMATCH" line)
                       (string/find "NAMING ERROR" line)
                       (string/find "MISSING" line)))
          (detail line)
          (++ shown)))))
  (when (s/exists? ".verify-build.log") (os/rm ".verify-build.log")))

# ===========================================================================
# 8. declared API endpoints serve
# ===========================================================================
#
# This was a live bug: `ApiRoute.preRender (\_ -> BackendTask.succeed [])`
# registers the pattern and emits **no file**, so `api-patterns.json` claimed
# `/api/orders` existed and Home's load button fetched a 404.
(defn check-8 []
  (note "8. Every declared API route produced a real response")

  (def patterns (slurp-json "dist/api-patterns.json"))
  (unless patterns
    (if (s/exists? "dist/api-patterns.json")
      (bad "could not parse dist/api-patterns.json")
      (bad "dist/api-patterns.json missing — did the build run?"))
    (break nil))

  (def problems @[])
  (var checked 0)
  (each entry patterns
    (def kind (get-or entry "kind" ""))
    (when (or (= kind "prerender") (= kind "prerender-with-fallback"))
      (var path "")
      (each part (get-or entry "pathPattern" @[])
        (when (= (get-or part "kind" "") "literal")
          (set path (if (= path "") (get-or part "value" "")
                       (string path "/" (get-or part "value" ""))))))
      (when (> (length path) 0)
        (++ checked)
        (def target (string "dist/" path))
        (if (not (os/stat target))
          (array/push problems
                      (string "/" path " is declared in api-patterns.json but dist/"
                              path " does not exist — ApiRoute.preRender with an "
                              "empty page list generates no file; use "
                              "ApiRoute.single for a route with no dynamic segment"))
          (do
            (def body (s/slurp target))
            (unless (try (do (j/decode body) true) ([_] false))
              (array/push problems (string "dist/" path " is not valid JSON: "
                                          (string/slice body 0 (min 80 (length body))))))))))

  (if (> (length problems) 0)
    (each problem problems (bad problem))
    (if (= checked 0)
      (ok "no static API routes are declared")
      (ok (string "all " checked " declared static API route(s) produced valid "
                  "JSON on disk"))))))

# ===========================================================================
# 9. cited evidence exists
# ===========================================================================
#
# `GUARANTEES.md` described `NoRouteState` as an "open gap" after the rule
# shipped. Full prose checking is impossible, but "the evidence you cite exists"
# is — and a citation to a deleted canary is a stale doc wearing a verifiable
# costume.
(defn check-9 []
  (note "9. Every evidence path cited in GUARANTEES.md exists")

  (def text (s/slurp-maybe "docs/GUARANTEES.md"))
  (unless text
    (bad "docs/GUARANTEES.md is missing")
    (break nil))

  (def cited @{})
  # Backticked paths beginning with `canary/` or `tests/`.
  (each name (s/quoted-atoms text)
    (when (and (or (string/has-prefix? "canary/" name)
                   (string/has-prefix? "tests/" name))
               (string/has-suffix? ".elm" name))
      (put cited name true)))
  # Rows like | ... | `Violations/Dead.elm` | are relative to canary/.
  (each line (string/split "\n" text)
    (when (string/has-prefix? "|" line)
      (each cell (string/split "|" line)
        (def name (string/trim cell))
        (when (and (string/has-prefix? "`" name)
                   (string/has-suffix? "`" name)
                   (> (length name) 2))
          (def inner (string/slice name 1 (- (length name) 1)))
          (when (and (string/has-suffix? ".elm" inner)
                     (not (or (string/has-prefix? "canary/" inner)
                              (string/has-prefix? "tests/" inner)
                              (string/has-prefix? "src/" inner)
                              (string/has-prefix? "app/" inner))))
            (put cited (string "canary/" inner) true))))))

  (when (= (length cited) 0)
    (bad "GUARANTEES.md cites no evidence paths — the doc claims nothing testable")
    (break nil))

  (def problems @[])
  (each rel (sorted-keys cited)
    (def bare (if (string/has-prefix? "canary/" rel)
                (string/slice rel (length "canary/"))
                rel))
    (def candidates @[rel (string "canary/" rel) (string "canary/src/" bare)])
    (unless (find |(os/stat $) candidates)
      (array/push problems (string "GUARANTEES.md cites `" rel "`, which exists at "
                                 "none of " (string/join candidates ", ")))))

  (if (> (length problems) 0)
    (each problem problems (bad problem))
    (ok (string (length cited) " cited evidence path(s) exist"))))

# ===========================================================================
# 10. format and tests
# ===========================================================================
#
# **Name the failing tests, not just the verdict.** A single "elm-test failed"
# cannot tell one row from another: a mutant the single-step suite catches and one
# only `SequenceTest` catches produce identical output.
(defn check-10 []
  (note "10. Format and tests")

  (def [fmt-code _ _] (run ["npx" "--yes" "elm-format" "--validate"
                            "src" "app" "tests" "review/src" "canary/src"]))
  (if (= fmt-code 0)
    (ok "elm-format clean")
    (bad "elm-format found unformatted files (run: npm run format)"))

  (def [test-code test-out test-err] (run ["npx" "--yes" "elm-test"]))
  # The Elm compiler writes `-- TYPE MISMATCH` and `` `elm make` failed `` to
  # **stderr**; the runner writes failing test names to stdout. Reading stdout
  # alone made a type-level guard look like a test named "no test named", and
  # every row asserting the guard fired escaped.
  (def test-text (string test-out test-err))
  (if (= test-code 0)
    (ok "elm-test passed")
    (do
      (def names @[])
      (each line (string/split "\n" test-out)
        (when (string/has-prefix? "✗ " line)
          (array/push names (string/slice line (length "✗ ")))))
      # A compile failure is not a failed test, and calling it one hides which
      # mechanism caught the mutant.
      (if (or (string/find "elm make" test-text) (string/find "-- TYPE MISMATCH" test-text))
        (bad "elm-test did not compile: the type-level guard fired")
        (bad (string "elm-test failed: "
                     (if (> (length names) 0)
                       (string/join names ", ")
                       "no test named")))))))

# ===========================================================================
# 11..18: the checks that live in their own scripts
# ===========================================================================
#
# Each prints `OK ...` or one `FAIL ...` per problem and exits 0 or 1, so the
# driver below turns a script's output into gate verdicts without re-deriving it.
(defn script-verdict
  "Run a janet script and translate its OK/FAIL lines into gate verdicts.

  `mode` is `:first` when only the first failing line should print (the shell
  version's `head -1`), `:all` otherwise."
  [script &opt mode]
  (def [code out err] (run ["janet" script]))
  (def text (string out err))
  (def lines (filter |(> (length (string/trim $)) 0) (string/split "\n" text)))
  (if (= code 0)
    (each line lines
      (when (string/has-prefix? "OK " line)
        (ok (string/slice line 3))))
    (do
      # In `:first` mode the shell folded the indented detail lines that follow
      # the first FAIL into that verdict (`tail -n +2 | tr '\n' ' '`), so a row
      # could assert which key raised the baseline. Without this the detail was
      # silently dropped and the row looked ESCAPED on a gate that had failed for
      # exactly the stated reason.
      (def fails @[])
      (eachp [index line] lines
        (when (string/has-prefix? "FAIL " line)
          (array/push fails [index (string/slice line 5)])))
      (if (= (length fails) 0)
        (bad (string script " produced no verdict"))
        (if (= mode :first)
          (do
            (def [index text] (first fails))
            (def details @[])
            (var j (inc index))
            (while (and (< j (length lines))
                        (string/has-prefix? "  " (get lines j)))
              (def t (string/trim (get lines j)))
              (when (> (length t) 0) (array/push details t))
              (++ j))
            (bad (if (> (length details) 0)
                   (string text ": " (string/join details " "))
                   text)))
          (each entry fails
            (bad (get entry 1))))))))

(def last-tick (os/clock))
(defn check-note [index heading]
  (note (string index ". " heading)))

(defn main [& args]
  (def root (s/abs ""))
  # **`os/time` truncates to whole seconds on macOS.** Using it made a 32-second
  # gate record `32` into a log the budget report reads as milliseconds, so a
  # slow gate looked 1000x faster than it was. `os/clock` is the wall clock with
  # sub-second resolution.
  (def started (os/clock))

  (check-0)
  (check-1)
  (check-2)
  (check-3)
  (check-4)
  (check-5)
  (check-6)
  (check-7)
  (check-8)
  (check-9)
  (check-10)

  (check-note "11" "Exactly one stylesheet, and it is the sanctioned one")
  (script-verdict "scripts/check-css.janet")

  (check-note "11b" "Every class the app renders has a rule in the shipped stylesheet")
  (if (s/exists? "dist/index.html")
    (script-verdict "scripts/check-classes-rendered.janet")
    (do (bad "check 11b needs dist/index.html; check 7 should have produced it")
        (set failures 1)))

  (check-note "11c" "`raw` is confined to the token module, budgeted, and spelled once")
  (def [_ filter-out _] (run ["npx" "--yes" "elm-review" "--config" "review"
                              "--rules" "Factory.NoRawLiteralEscape"]))
  (if (string/find "UNKNOWN FILTERED RULE" filter-out)
    (bad "Factory.NoRawLiteralEscape is not registered, so nothing enforces 11c")
    (ok "enforced by Factory.NoRawLiteralEscape (check 1 is its verdict)"))

  (check-note "11d" "The stylesheet is exactly the safelist, and stays within budget")
  (script-verdict "scripts/check-css-exact.janet")

  (check-note "12" "The add-a-page recipe describes this tree")
  (script-verdict "scripts/check-recipe.janet")

  (check-note "13-15, 21-23"
              "Comments, doc pointers, glossary, row count, labels, portability")
  (script-verdict "scripts/doc-integrity.janet")

  (check-note "16" "The lint baseline has not grown")
  (script-verdict "scripts/lint-ratchet.janet" :first)

  (check-note "17" "ADR numbering is unique, gapless and indexed")
  (script-verdict "scripts/adr-hygiene.janet" :first)

  (check-note "18" "Every silenced rule has a reason")
  (script-verdict "scripts/lint-opt-outs.janet" :first)

  # Record the wall time so a regression is visible as a number rather than as a
  # feeling (ADR 0017). Recording never fails a run.
  (try
    (run ["janet" "scripts/budget.janet" "record" "verify"
          (string (math/floor (* 1000 (- (os/clock) started))))])
    ([_] nil))

  (note "Result")
  (if (= failures 0)
    (print "  \e[32mAll checks passed.\e[0m")
    (print "  \e[31mVerification failed. Do not merge.\e[0m"))
  (os/exit (if (= failures 0) 0 1)))