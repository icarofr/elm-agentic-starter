"""Install the git hooks (ADR 0018).

Run `npm run hooks` after cloning. It is not run automatically on install:
silently rewriting `.git/hooks` during `npm install` is surprising, and a hook you
did not ask for is a hook you delete.

Idempotent: running it twice is fine, and it refuses to overwrite a hook it did
not install unless `--force` is given.
"""

import os
import stat
import subprocess
import sys


MARKER = "managed by scripts/install-hooks.py"


def hooks_dir():
    result = subprocess.run(
        ["git", "rev-parse", "--git-path", "hooks"],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        return None
    return result.stdout.strip()


def main(argv):
    force = "--force" in argv
    directory = hooks_dir()
    if directory is None:
        print("not a git repository", file=sys.stderr)
        return 1

    source = os.path.join("scripts", "hooks", "pre-commit")
    target = os.path.join(directory, "pre-commit")
    os.makedirs(directory, exist_ok=True)

    if os.path.exists(target) and not force:
        existing = open(target).read()
        if MARKER not in existing:
            print(
                f"refusing to overwrite {target}: it was not installed by this script.\n"
                f"  Move it aside, or re-run with --force.",
                file=sys.stderr,
            )
            return 1

    body = open(source).read().replace("#!/bin/sh\n", f"#!/bin/sh\n# {MARKER}\n", 1)
    with open(target, "w") as handle:
        handle.write(body)
    os.chmod(target, os.stat(target).st_mode | stat.S_IXUSR)

    print(f"OK installed {target}")
    print("  the hook runs the change-scoped check; `git commit --no-verify` skips it")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
