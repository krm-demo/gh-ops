#!/usr/bin/env bash
# Makes GitHub delete a branch by itself when its pull request is merged (Settings → General → "Automatically delete
# head branches"), in every repository of an owner or in the ones named. Protected branches are never deleted, and a
# deleted branch can be restored from its pull request. Branches merged earlier stay: see delete-merged-branches.sh.
#
#   set-auto-delete-branches.sh [--owner <user or org>] [--off] [<repo> ...]
#
# Shows the list first and asks. Needs a gh login that administers the repositories. Works with the bash 3.2 of macOS.
set -euo pipefail
ask() {   # a yes/no question on the terminal, also when this script came through a pipe or bash <(...)
  local ok=""
  if (: < /dev/tty) 2>/dev/null; then read -r -p "$1 [y/N] " ok < /dev/tty || true; else read -r -p "$1 [y/N] " ok || true; fi
  [ "$ok" = y ]
}

OWNER=""; REPOS=""; WANT=true
while [ $# -gt 0 ]; do
  case "$1" in
    --owner) OWNER=$2; shift 2 ;;
    --off) WANT=false; shift ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) REPOS="$REPOS $1"; shift ;;
  esac
done
OWNER=${OWNER:-$(gh api user --jq .login)}
[ -n "$REPOS" ] || REPOS=$(gh repo list "$OWNER" --limit 300 --no-archived --source --json name --jq '.[].name')
name_of() { if [ "$1" = true ]; then echo on; else echo off; fi; }

echo "== automatic deletion of merged branches, $OWNER"
CHANGE=""; COUNT=0; FAILED=0
for repo in $REPOS; do
  now=$(gh api "repos/$OWNER/$repo" --jq '.delete_branch_on_merge | tostring') || { FAILED=1; continue; }
  case "$now" in
    "$WANT") printf '  %-24s %s (no change)\n' "$repo" "$(name_of "$now")" ;;
    true|false)
      printf '  %-24s %s → %s\n' "$repo" "$(name_of "$now")" "$(name_of "$WANT")"
      CHANGE="$CHANGE $repo"; COUNT=$((COUNT + 1)) ;;
    *) printf '  %-24s skipped: this gh login does not administer it\n' "$repo"; FAILED=1 ;;   # GitHub hides the setting
  esac
done
[ $COUNT -gt 0 ] || { echo "nothing to change"; exit $FAILED; }

ask "Turn it $(name_of "$WANT") in $COUNT of them?" || exit 1
for repo in $CHANGE; do
  if now=$(gh api -X PATCH "repos/$OWNER/$repo" -F delete_branch_on_merge=$WANT --jq '.delete_branch_on_merge | tostring') &&
     [ "$now" = "$WANT" ]; then
    echo "  done: $repo $(name_of "$now")"
  else
    echo "  could not change: $repo"; FAILED=1
  fi
done
exit $FAILED
