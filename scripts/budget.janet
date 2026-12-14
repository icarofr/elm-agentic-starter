#!/usr/bin/env janet
# Stage budgets: measure, never gate (ADR 0017).
#
# Records the wall time of each named stage to the git common directory, shared by
# every worktree and never committed. Reporting compares the median of the last
# ten runs against a fixed budget. It ALWAYS exits 0.
#
# **Why never non-zero.** Once the gate is enforced, its wall time becomes a
# target, and the cheapest way to hit a target is to check less. A slow stage is a
# defect to report, not a build to break.
#
# Usage:
#     janet scripts/budget.janet record <stage> <milliseconds>
#     janet scripts/budget.janet report
#
# Exit codes: always 0.

(import ./janet/lib/support :prefix "s/")
(import ./janet/lib/json :prefix "j/")

# `pre-commit` is not listed: the hook runs `scripts/check.janet`, which records
# itself under `check`. A second entry would measure the same wall time twice.
(def budgets @{"check" 2000 "verify" 30000})

(def samples-wanted 10)

(defn git-common-dir
  "The shared git directory, so every worktree writes to one log. nil when this
  is not a git checkout — recording then does nothing rather than failing."
  []
  (def handle (os/spawn ["git" "rev-parse" "--git-common-dir"]
                        :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (:wait handle)
  (def dir (string/trim (or out "")))
  (if (= dir "") nil dir))

(defn log-path []
  (def common (git-common-dir))
  (if common (string common "/verify-times.log") nil))

(defn record [stage milliseconds]
  (def path (log-path))
  (when path
    # Recording never fails a run.
    (try
      (with [handle (file/open path :a)]
        (file/write handle
                    (string (j/encode {"stage" stage "ms" (scan-number milliseconds)}) "\n")))
      ([_] nil)))
  0)

(defn read-samples []
  (def path (log-path))
  (if (not path)
    @[]
    (do
      (def text (try (s/slurp path) ([_] nil)))
      (if (not text)
        @[]
        (do
          (def rows @[])
          (each line (string/split "\n" text)
            (when (> (length (string/trim line)) 0)
              (try
                (array/push rows (j/decode line))
                ([_] nil))))
          rows)))))

(defn median
  "The middle value; for an even count, the mean of the two middles — the same
  definition `statistics.median` uses, so a report is comparable across the port."
  [times]
  (def sorted (sort times))
  (def n (length sorted))
  (if (odd? n)
    (get sorted (/ (- n 1) 2))
    (/ (+ (get sorted (- (/ n 2) 1)) (get sorted (/ n 2))) 2)))

(defn report []
  (def samples (read-samples))
  (def known (sort (distinct (array/concat (keys budgets)
                                           (map |(get $ "stage") samples)))))
  (def over @[])
  (each stage known
    (def times (slice (filter |(= (get $ "stage") stage) samples)
                      0))
    (def recent (if (> (length times) samples-wanted)
                  (slice times (- (length times) samples-wanted))
                  times))
    (def budget (get budgets stage))
    # `{stage:<12}` / `{count:>2}` in the Python original: the stage is padded
    # to 12 columns and the count right-aligned in two. Fixed three-space gaps
    # did not match that layout, and the self-test row asserting the exact
    # `verify        3 run(s)   unjudged` text broke.
    (def row (string/format "  %-12s %2d run(s)   " stage (length recent)))
    (cond
      (not budget)
        (print (string row "no budget"))

      (< (length recent) samples-wanted)
        (print (string row "unjudged (needs " samples-wanted ")"))

      (let [med (median (map |(get $ "ms") recent))]
        (when (> med budget) (array/push over stage))
        (defn pad [n width]
          (def text (string n))
          (string (string/repeat " " (max 0 (- width (length text)))) text))
        (print (string row "median " (pad med 5) "ms   budget "
                       (pad budget 5) "ms   "
                       (if (> med budget) "OVER" "PASS"))))))

  (print (if (> (length over) 0)
           (string "RESULT: FAIL (" (string/join over ", ") " over budget)")
           "RESULT: PASS"))
  # Never a failure (ADR 0017).
  0)

(defn main [& args]
  # `args` is `(script-path flag ...)`; the flags start at index 1.
  (def argv (slice args 1))
  (if (and (>= (length argv) 1) (= (get argv 0) "record"))
    (if (>= (length argv) 3)
      (record (get argv 1) (get argv 2))
      0)
    (report)))
