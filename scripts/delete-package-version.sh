#!/usr/bin/env bash
# Deletes one version of every package of an owner in GitHub Packages that has it: what is left after a release that
# stopped half-way (some modules uploaded, the rest not; GitHub Packages never takes a version twice, so the next run
# of the same version fails until these are gone).
#
#   delete-package-version.sh <version> [--owner <user or org>] [--type maven|npm|container|nuget|rubygems]
#
# Shows the list, asks, deletes, checks. Needs gh with the scopes read:packages and delete:packages
# (it asks once: gh auth refresh -s read:packages,delete:packages). Works with the bash 3.2 of macOS.
set -euo pipefail
ask() {   # a yes/no question on the terminal, also when this script came through a pipe or bash <(...)
  local ok=""
  if [ -r /dev/tty ]; then read -r -p "$1 [y/N] " ok < /dev/tty; else read -r -p "$1 [y/N] " ok; fi
  [ "$ok" = y ]
}

VERSION=""; OWNER=""; TYPE=maven
while [ $# -gt 0 ]; do
  case "$1" in
    --owner) OWNER=$2; shift 2 ;;
    --type)  TYPE=$2; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) VERSION=$1; shift ;;
  esac
done
[ -n "$VERSION" ] || { echo "usage: delete-package-version.sh <version> [--owner <owner>] [--type maven]" >&2; exit 2; }
LOGIN=$(gh api user --jq .login)
OWNER=${OWNER:-$LOGIN}
if [ "$OWNER" = "$LOGIN" ]; then API=/user/packages; else kind=users; [ "$(gh api "users/$OWNER" --jq .type)" = Organization ] && kind=orgs
  API="/$kind/$OWNER/packages"; fi
echo "gh is logged in as $LOGIN; packages of $OWNER ($TYPE), version $VERSION"

if ! gh api "$API?package_type=$TYPE&per_page=1" --silent 2>/dev/null; then
  echo "gh needs the scopes read:packages and delete:packages (once, in the browser):"
  gh auth refresh -h github.com -s read:packages,delete:packages
fi

LIST=$(mktemp)
trap 'rm -f "$LIST"' EXIT
gh api --paginate "$API?package_type=$TYPE&per_page=100" --jq '.[].name' |
while IFS= read -r pkg; do
  gh api --paginate "$API/$TYPE/$pkg/versions?per_page=100" \
    --jq ".[] | select(.name == \"$VERSION\") | \"\(.id)\t$pkg\""
done > "$LIST"

if [ ! -s "$LIST" ]; then echo "no package of $OWNER has $VERSION"; exit 0; fi
awk -F'\t' '{ printf "  %-12s %s\n", $1, $2 }' "$LIST"
ask "Delete $VERSION of these $(wc -l < "$LIST" | tr -d ' ') packages?" || exit 1

failed=0
while IFS=$'\t' read -r id pkg; do
  if gh api -X DELETE "$API/$TYPE/$pkg/versions/$id" >/dev/null; then
    echo "  deleted: $pkg $VERSION"
  else
    echo "  could not delete: $pkg $VERSION (the only version of a package can't be deleted: delete the package)"
    failed=1
  fi
done < "$LIST"
exit $failed
