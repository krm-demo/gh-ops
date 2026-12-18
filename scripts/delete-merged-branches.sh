#!/usr/bin/env bash
# Deletes the branches whose pull requests are all done (merged, or closed without merge), in every repository of an
# owner or in the ones named. Kept: the default branch, protected branches, gh-pages, a branch with an open pull
# request, and a branch that never had one (listed at the end, for you to look at).
#
#   delete-merged-branches.sh [--owner <user or org>] [<repo> ...]
#
# Shows the list first and asks. Needs only the usual gh login. Works with the bash 3.2 of macOS.
set -euo pipefail
ask() {   # a yes/no question on the terminal, also when this script came through a pipe or bash <(...)
  local ok=""
  if [ -r /dev/tty ]; then read -r -p "$1 [y/N] " ok < /dev/tty; else read -r -p "$1 [y/N] " ok; fi
  [ "$ok" = y ]
}

OWNER=""; REPOS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --owner) OWNER=$2; shift 2 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) REPOS="$REPOS $1"; shift ;;
  esac
done
OWNER=${OWNER:-$(gh api user --jq .login)}
[ -n "$REPOS" ] || REPOS=$(gh repo list "$OWNER" --limit 300 --no-archived --source --json name --jq '.[].name')

DONE=$(mktemp); NOPR=$(mktemp)
trap 'rm -f "$DONE" "$NOPR"' EXIT
for repo in $REPOS; do
  default=$(gh api "repos/$OWNER/$repo" --jq .default_branch)
  printf '%s ' "$repo" >&2
  gh api --paginate "repos/$OWNER/$repo/branches?per_page=100" --jq '.[] | select(.protected | not) | .name' |
  while IFS= read -r branch; do
    case "$branch" in "$default"|gh-pages) continue ;; esac
    states=$(gh api "repos/$OWNER/$repo/pulls?state=all&per_page=100&head=$OWNER:$branch" \
      --jq '.[] | if .merged_at then "merged #\(.number)" elif .state == "closed" then "closed #\(.number)" else "open #\(.number)" end' |
      tr '\n' ' ')
    if [ -z "$states" ]; then
      printf '%s\t%s\n' "$repo" "$branch" >> "$NOPR"
    else
      case "$states" in *open*) continue ;; esac
      printf '%s\t%s\t%s\n' "$repo" "$branch" "$states" >> "$DONE"
    fi
  done
done
echo >&2

echo "== branches whose pull requests are all merged or closed (to delete)"
if [ -s "$DONE" ]; then awk -F'\t' '{ printf "  %-24s %-48s %s\n", $1, $2, $3 }' "$DONE"; else echo "  none"; fi
if [ -s "$NOPR" ]; then
  echo "== branches without any pull request (kept; look at them yourself)"
  awk -F'\t' '{ printf "  %-24s %s\n", $1, $2 }' "$NOPR"
fi
[ -s "$DONE" ] || exit 0
ask "Delete the $(wc -l < "$DONE" | tr -d ' ') branches of the first list?" || exit 1
while IFS=$'\t' read -r repo branch _; do
  if gh api -X DELETE "repos/$OWNER/$repo/git/refs/heads/$branch" >/dev/null; then
    echo "  deleted: $repo $branch"
  else
    echo "  could not delete: $repo $branch"
  fi
done < "$DONE"
