#!/usr/bin/env bash
# Deletes old GitHub Actions artifacts. Those of private repositories fill the storage quota of the account; when it
# is full, every actions/upload-artifact fails ("Artifact storage quota has been hit"). Public repositories don't count
# against the quota; --all takes them too.
#
#   delete-old-artifacts.sh [--owner <user or org>] [--days N (default 3)] [--all] [<repo> ...]
#
# Prints a table per repository (all, and what is older than N days), asks, deletes. GitHub recounts the storage
# within a few hours. Needs only the usual gh login. Works with the bash 3.2 of macOS.
set -euo pipefail
ask() {   # a yes/no question on the terminal, also when this script came through a pipe or bash <(...)
  local ok=""
  if [ -r /dev/tty ]; then read -r -p "$1 [y/N] " ok < /dev/tty; else read -r -p "$1 [y/N] " ok; fi
  [ "$ok" = y ]
}

OWNER=""; DAYS=3; VISIBILITY=private; REPOS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --owner) OWNER=$2; shift 2 ;;
    --days)  DAYS=$2; shift 2 ;;
    --all)   VISIBILITY=""; shift ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) REPOS="$REPOS $1"; shift ;;
  esac
done
OWNER=${OWNER:-$(gh api user --jq .login)}
if [ -z "$REPOS" ]; then
  REPOS=$(gh repo list "$OWNER" --limit 300 ${VISIBILITY:+--visibility "$VISIBILITY"} --json name --jq '.[].name')
fi
CUTOFF=$(date -u -v-"${DAYS}"d +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "-$DAYS days" +%Y-%m-%dT%H:%M:%SZ)

LIST=$(mktemp)
trap 'rm -f "$LIST"' EXIT
for repo in $REPOS; do
  gh api --paginate "repos/$OWNER/$repo/actions/artifacts?per_page=100" \
    --jq ".artifacts[] | select(.expired | not) | \"\(.id)\t$repo\t\(.size_in_bytes)\t\(.created_at)\t\(.name)\"" \
    >> "$LIST" || echo "  (could not list $repo)" >&2
done
if [ ! -s "$LIST" ]; then echo "no artifacts"; exit 0; fi
printf '  %-28s %8s %10s   %8s %10s\n' repository all MB "to del" MB
awk -F'\t' -v c="$CUTOFF" '
  { all[$2] += $3; n[$2]++; if ($4 < c) { old[$2] += $3; m[$2]++ } }
  END { for (r in all) printf "  %-28s %8d %10.1f   %8d %10.1f\n", r, n[r], all[r]/1048576, m[r], old[r]/1048576 }' "$LIST" | sort
OLD=$(awk -F'\t' -v c="$CUTOFF" '$4 < c { s += $3; n++ } END { printf "%d artifacts, %.1f MB", n, s/1048576 }' "$LIST")
echo "  older than $DAYS days: $OLD"
case "$OLD" in 0\ *) exit 0 ;; esac
ask "Delete them?" || exit 1
awk -F'\t' -v c="$CUTOFF" '$4 < c { print $1 "\t" $2 }' "$LIST" |
while IFS=$'\t' read -r id repo; do
  gh api -X DELETE "repos/$OWNER/$repo/actions/artifacts/$id" && printf '.'
done
echo
echo "done; GitHub recounts the storage within a few hours (Settings > Billing and plans > Usage)"
