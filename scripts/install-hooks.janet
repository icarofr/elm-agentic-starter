#!/usr/bin/env janet
# Install the git hooks (ADR 0018).
#
# Run `npm run hooks` after cloning. It is not run automatically on install:
# silently rewriting `.git/hooks` during `npm install` is surprising, and a hook
# you did not ask for is a hook you delete.
#
# Idempotent: running it twice is fine, and it refuses to overwrite a hook it did
# not install unless `--force` is given.
#
# Usage:
#     janet scripts/install-hooks.janet [--force]
#
# Exit codes: 0 installed or already ours, 1 refused or not a repository.

(import ./janet/lib/support :prefix "s/")

(def MARKER "managed by scripts/install-hooks.janet")

(defn hooks-dir
  "The hooks directory, honouring `core.hooksPath` and worktrees because git
  answers it. nil when this is not a repository."
  []
  (def handle (os/spawn ["git" "rev-parse" "--git-path" "hooks"]
                        :p {:out :pipe :err :pipe}))
  (def out (:read (get handle :out) :all))
  (def code (:wait handle))
  (def dir (string/trim (or out "")))
  (if (or (not= code 0) (= dir "")) nil dir))

(defn main [& args]
  (def argv (slice args 1))
  (def force (s/in-set? "--force" argv))
  (def directory (hooks-dir))
  (unless directory
    (print "not a git repository")
    (os/exit 1))

  (def source "scripts/hooks/pre-commit")
  (def target (string directory "/pre-commit"))

  (unless (os/stat directory)
    (os/mkdir directory))

  (when (and (os/stat target) (not force))
    (def existing (or (s/slurp-maybe target) ""))
    (unless (string/find MARKER existing)
      (print (string "refusing to overwrite " target
                     ": it was not installed by this script."))
      (print "  Move it aside, or re-run with --force.")
      (os/exit 1)))

  # Insert the marker line after whichever shebang the hook carries, so the
  # installed hook stays executable under `janet` and remains recognisable.
  (def body
    (let [text (s/slurp source)
          newline (string/find "\n" text)]
      (if newline
        (string (string/slice text 0 (inc newline)) "# " MARKER "\n"
                (string/slice text (inc newline)))
        (string "# " MARKER "\n" text))))
  (with [handle (file/open target :w)]
    (file/write handle body))
  # **Janet has no chmod.** `os/stat` answers `:file`/`:directory`, not a mode
  # integer, and there is no `os/chmod` in core. Shelling out to an absolute
  # `/bin/chmod` is the portable answer; `os/execute` does not consult `PATH`.
  (unless (zero? (os/execute ["/bin/chmod" "+x" target] :p))
    (print (string "could not mark " target " executable"))
    (os/exit 1))

  (print (string "OK installed " target))
  (print "  the hook runs the change-scoped check; `git commit --no-verify` skips it"))