#!/usr/bin/env bash
# arg-token-lint.sh — literal argument-token lint for skill and command bodies.
#
# Claude Code replaces `$0`…`$9` in a SKILL.md or command body with the caller's
# positional arguments, so a Swift closure such as `{ $0.name }` reaches the
# model as `{ <first argument>.name }` whenever the skill is loaded with one.
# Use a named closure parameter, `"${1}"` in shell, or a price without `$`.
#
# The `\$0` escape is rejected too: a direct Read of the file shows the
# backslash, which is not valid Swift.
#
# Reference files are exempt because they are only read, never substituted.
#
# Usage:
#   arg-token-lint.sh              # lint skills/**/SKILL.md and commands/*.md
#   arg-token-lint.sh --self-test  # verify the guard against temp fixtures
#
# Exit codes: 0 = clean, 1 = violation, 2 = usage error or nothing to lint.
#
# CI / repo-maintenance helper only — never read by agents at runtime.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# lint <repo-root> — prints file:line:text per violation.
lint() {
  local dir="$1" f files=0 bad=0
  while IFS= read -r f; do
    files=$((files + 1))
    if (cd "$dir" && grep -nHE '\$[0-9]' "$f"); then bad=1; fi
  done < <(cd "$dir" && { find skills -name SKILL.md; find commands -name '*.md'; } | sort)
  [ "$files" -gt 0 ] || { echo "arg-token-lint: no files found" >&2; return 2; }
  return "$bad"
}

self_test() {
  local tmp rc sample
  tmp="$(mktemp -d)"
  trap 'rm -rf -- "$tmp"' RETURN
  mkdir -p "$tmp/skills/a/references" "$tmp/commands"

  rc=0; lint "$tmp" > /dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || { echo "self-test: empty tree not exit 2 (rc $rc)" >&2; return 1; }

  # shellcheck disable=SC2016
  printf '%s\n' '$ARGUMENTS' '$ARGUMENTS[0]' 'curl "${1}"' > "$tmp/skills/a/SKILL.md"
  # shellcheck disable=SC2016
  printf '%s\n' 'xs.map { $0.id }' > "$tmp/skills/a/references/r.md"
  printf 'ok\n' > "$tmp/commands/c.md"
  lint "$tmp" > /dev/null || { echo "self-test: clean fixture flagged" >&2; return 1; }

  # shellcheck disable=SC2016
  for sample in 'xs.map { $0.id }' 'costs $1.99' 'xs.map { \$0.id }'; do
    printf '%s\n' "$sample" > "$tmp/commands/c.md"
    rc=0; lint "$tmp" > /dev/null || rc=$?
    [ "$rc" -eq 1 ] || { echo "self-test: not flagged (rc $rc): $sample" >&2; return 1; }
  done

  echo "arg-token-lint: self-test OK"
}

case "${1:-}" in
  "")
    if lint "$root"; then echo "arg-token-lint: OK"; else rc=$?; echo "arg-token-lint: FAIL" >&2; exit "$rc"; fi
    ;;
  --self-test) self_test ;;
  *) echo "usage: arg-token-lint.sh [--self-test]" >&2; exit 2 ;;
esac
