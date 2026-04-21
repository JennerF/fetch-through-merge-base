#!/bin/bash
#
# git_ungraft: inspect the grafted commits recorded in .git/shallow and
# remove any whose parent commits are all locally present.
#
# Shell rewrite of git_ungraft.py (originally from
# https://github.com/chrillof/git-ungraft) to drop the Python dependency.
#
# Usage:
#   git_ungraft.sh [-n] [-C <path>]
#     -n, --dry-run    Print what would be ungrafted; do not modify
#                      .git/shallow.
#     -C, --git-dir    Path inside the target git repository (default: .).

set -euo pipefail

dry_run=false
git_dir="."

while [ $# -gt 0 ]; do
  case "$1" in
    -n|--dry-run) dry_run=true; shift ;;
    -C|--git-dir) git_dir="$2"; shift 2 ;;
    -h|--help)
      sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

root="$(git -C "$git_dir" rev-parse --show-toplevel)"
shallow_file="$(git -C "$root" rev-parse --git-path shallow)"

candidates=()
remaining=()

if [ -f "$shallow_file" ]; then
  while IFS= read -r sha; do
    [ -z "$sha" ] && continue

    # Extract parents from the header only. `git show --format=%P` would
    # be simpler, but fails when the parent commit object is missing
    # (common for shallow clones, which is exactly when this matters).
    # awk exits at the blank line that separates header from message, so
    # message body lines starting with "parent " are ignored.
    parents="$(git -C "$root" cat-file -p "$sha" | awk '/^$/{exit} /^parent /{print $2}')"

    all_present=true
    for p in $parents; do
      if ! git -C "$root" cat-file -e "$p" 2>/dev/null; then
        all_present=false
        break
      fi
    done

    if $all_present; then
      candidates+=("$sha")
    else
      remaining+=("$sha")
    fi
  done < "$shallow_file"
fi

if [ "${#candidates[@]}" -gt 0 ] && ! $dry_run; then
  tmp="$(mktemp)"
  if [ "${#remaining[@]}" -gt 0 ]; then
    printf '%s\n' "${remaining[@]}" > "$tmp"
  fi
  mv "$tmp" "$shallow_file"
fi

if [ "${#candidates[@]}" -gt 0 ]; then
  if $dry_run; then
    prefix="Would ungraft "
  else
    prefix="Ungrafted "
  fi
  printf "${prefix}%s\n" "${candidates[@]}"
else
  echo "No candidate commits to ungrafft"
fi
