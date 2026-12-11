#!/usr/bin/env bash
# The change-scoped check: what the commit hook runs, and what you run while
# working. It selects the checks the diff reaches, reusing the same scripts as
# `verify.sh`, so a check cannot exist in one and not the other (ADR 0016).
#
# Fails closed: an unrecognised path runs everything (ADR 0016).
#
# Usage:  npm run check            # against origin/main, else HEAD^
#         npm run check -- --all   # everything, no selection
#         npm run check -- --base=<ref>
set -uo pipefail
cd "$(dirname "$0")/.."

start=$(python3 -c 'import time;print(int(time.time()*1000))')

# The verdict names what failed, never what ran: a verdict that names the wrong
# check is the lying-green this repo exists to prevent.
failed=()
passed=()
skipped=()

red() { printf '\033[31m%s\033[0m' "$1"; }
green() { printf '\033[32m%s\033[0m' "$1"; }
note() { printf '  %-52s' "$1"; }
pass() { green "PASS"; echo; passed+=("$1"); }
flunk() {
  red "FAIL"; echo
  [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/    /'
  failed+=("$1")
}

base=""
for arg in "$@"; do
  case "$arg" in
    --all) base="ALL" ;;
    --base=*) base="${arg#--base=}" ;;
  esac
done

if [ -z "$base" ]; then
  if git rev-parse --verify --quiet origin/main >/dev/null 2>&1; then
    base=$(git merge-base origin/main HEAD 2>/dev/null || echo "")
  fi
  [ -z "$base" ] && base=$(git rev-parse --verify --quiet HEAD^ 2>/dev/null || echo "")
fi

if [ "$base" = "ALL" ]; then
  changed=$(git ls-files)
else
  changed=$(
    { git diff --name-only ${base:+"$base"}; git diff --name-only --cached; git ls-files --others --exclude-standard; } 2>/dev/null | sort -u
  )
fi

# Map each path to the checks it reaches. Anything that matches no rule is
# unknown, which forces the full run.
elm_app=0; docs=0; unknown=0
while IFS= read -r path; do
  [ -z "$path" ] && continue
  case "$path" in
    .scratch/*|*.log) ;;
    src/*|app/*|tests/*|elm.json|review/*) elm_app=1 ;;
    docs/*|*.md) docs=1 ;;
    *) unknown=1 ;;
  esac
done <<< "$changed"

[ "$unknown" = "1" ] && { elm_app=1; docs=1; }

# ------------------------------------------------------------ the Elm checks
if [ "$elm_app" = "1" ]; then
  note "format"
  if npm run --silent format:check >/dev/null 2>&1; then pass format; else flunk format "run: npm run format"; fi

  note "review (zero findings)"
  if npm run --silent review >/dev/null 2>&1; then pass review; else flunk review "run: npm run review"; fi

  note "lint ratchet"
  if out=$(python3 scripts/lint-ratchet.py 2>&1); then pass ratchet; else flunk ratchet "$out"; fi
else
  skipped+=("format" "review" "ratchet")
fi

# --------------------------------------------------------------- doc checks
if [ "$docs" = "1" ]; then
  note "comments, doc pointers, glossary"
  if out=$(python3 scripts/doc-integrity.py 2>&1); then pass docs; else flunk docs "$out"; fi
else
  skipped+=("doc integrity")
fi

# ---------------------------------------------------------------- the verdict
elapsed=$(( $(python3 -c 'import time;print(int(time.time()*1000))') - start ))
python3 scripts/budget.py record check "$elapsed" >/dev/null 2>&1 || true

[ "${#skipped[@]}" -gt 0 ] && printf '  skipped: %s\n' "$(IFS=,; echo "${skipped[*]}")"
printf '\n'
if [ "${#failed[@]}" = "0" ]; then
  printf 'RESULT: PASS (%d check(s), %ss)\n' "${#passed[@]}" "$((elapsed / 1000))"
  exit 0
fi
printf 'RESULT: FAIL (%s)\n' "$(IFS=,; echo "${failed[*]}")"
exit 1
