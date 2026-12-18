#!/usr/bin/env bash
# Sets how a repository looks on GitHub: description, homepage, topics, and the social preview (the picture shown
# when a link to the repository is shared).
#
#   set-repo-look.sh [--owner O] <repo> [--description TEXT] [--homepage URL] [--topics a,b,c] [--preview FILE|URL]
#
# Only what is given changes; --topics replaces the whole list. --preview takes a PNG or JPG (a file, a URL, or a
# path in the repository such as assets/social-preview.png); without it the repository's own
# assets/social-preview.png is used when there is one. GitHub has no API for the social preview, so the script gets
# the picture ready, opens the settings page and waits while you upload it (Social preview → Edit → Upload an
# image…), then checks that GitHub has it. Shows the changes first and asks. Works with the bash 3.2 of macOS.
set -euo pipefail
ask() {   # a yes/no question on the terminal, also when this script came through a pipe or bash <(...)
  local ok=""
  if (: < /dev/tty) 2>/dev/null; then read -r -p "$1 [y/N] " ok < /dev/tty || true; else read -r -p "$1 [y/N] " ok || true; fi
  [ "$ok" = y ]
}
pause() { if (: < /dev/tty) 2>/dev/null; then read -r -p "$1" _ < /dev/tty || true; else read -r -p "$1" _ || true; fi; }

OWNER=""; REPO=""; DESC=""; HOME_URL=""; TOPICS=""; PREVIEW=""
SET_DESC=no; SET_HOME=no; SET_TOPICS=no
while [ $# -gt 0 ]; do
  case "$1" in
    --owner) OWNER=$2; shift 2 ;;
    --description) DESC=$2; SET_DESC=yes; shift 2 ;;
    --homepage) HOME_URL=$2; SET_HOME=yes; shift 2 ;;
    --topics) TOPICS=$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]' | tr -d ' '); SET_TOPICS=yes; shift 2 ;;
    --preview) PREVIEW=$2; shift 2 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) REPO=$1; shift ;;
  esac
done
[ -n "$REPO" ] || { sed -n '2,12p' "$0"; exit 2; }
OWNER=${OWNER:-$(gh api user --jq .login)}
R="$OWNER/$REPO"

cur_desc=$(gh api "repos/$R" --jq '.description // ""')
cur_home=$(gh api "repos/$R" --jq '.homepage // ""')
cur_topics=$(gh api "repos/$R/topics" --jq '.names | join(",")')

# The picture: a URL, a local file, or a path in the repository (its default branch).
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
PIC=""
from_repo() { gh api -H "Accept: application/vnd.github.raw" "repos/$R/contents/$1" > "$WORK/pic" 2>/dev/null; }
if [ -n "$PREVIEW" ]; then
  case "$PREVIEW" in
    http://*|https://*) curl -fsSL --retry 3 -o "$WORK/pic" "$PREVIEW" || { echo "cannot download $PREVIEW" >&2; exit 1; } ;;
    *) if [ -f "$PREVIEW" ]; then cp "$PREVIEW" "$WORK/pic"; else from_repo "$PREVIEW" || { echo "no file $PREVIEW, here or in $R" >&2; exit 1; }; fi ;;
  esac
  PIC=$PREVIEW
elif from_repo assets/social-preview.png; then
  PIC="assets/social-preview.png of $R"
fi
if [ -n "$PIC" ]; then
  magic=$(head -c 4 "$WORK/pic" | od -An -tx1 | tr -d ' \n')
  case "$magic" in
    89504e47) ext=png; dims=$(head -c 24 "$WORK/pic" | tail -c 8 | od -An -tu1 |
                awk '{ printf "%dx%d", $1*16777216+$2*65536+$3*256+$4, $5*16777216+$6*65536+$7*256+$8 }') ;;
    ffd8ff*) ext=jpg; dims="?" ;;
    *) echo "$PIC is not a PNG or JPG" >&2; exit 1 ;;
  esac
  bytes=$(wc -c < "$WORK/pic" | tr -d ' ')
  [ "$bytes" -le 1048576 ] || { echo "$PIC has $bytes bytes; GitHub takes at most 1 MB" >&2; exit 1; }
fi

echo "== $R"
changes=0
show() { if [ "$2" = "$3" ]; then printf '  %-12s %s (no change)\n' "$1" "$2"; else printf '  %-12s %s\n  %-12s → %s\n' "$1" "${2:-(none)}" "" "$3"; changes=$((changes + 1)); fi; }
[ $SET_DESC = yes ] && show description "$cur_desc" "$DESC"
[ $SET_HOME = yes ] && show homepage "$cur_home" "$HOME_URL"
[ $SET_TOPICS = yes ] && show topics "$cur_topics" "$TOPICS"
[ -n "$PIC" ] && printf '  %-12s %s (%s, %s, %s bytes; GitHub suggests 1280x640)\n' "preview" "$PIC" "$ext" "$dims" "$bytes"
[ $changes -gt 0 ] || [ -n "$PIC" ] || { echo "nothing to change"; exit 0; }

if [ $changes -gt 0 ]; then
  ask "Apply these changes to $R?" || exit 1
  [ $SET_DESC = yes ] && [ "$cur_desc" != "$DESC" ] && gh api -X PATCH "repos/$R" -f description="$DESC" --silent
  [ $SET_HOME = yes ] && [ "$cur_home" != "$HOME_URL" ] && gh api -X PATCH "repos/$R" -f homepage="$HOME_URL" --silent
  if [ $SET_TOPICS = yes ] && [ "$cur_topics" != "$TOPICS" ]; then
    set --   # the topics as names[]=...
    old_ifs=$IFS; IFS=,
    for t in $TOPICS; do [ -n "$t" ] && set -- "$@" -f "names[]=$t"; done
    IFS=$old_ifs
    if [ $# -gt 0 ]; then gh api -X PUT "repos/$R/topics" "$@" --silent
    else gh api -X PUT "repos/$R/topics" --input - --silent <<< '{"names": []}'; fi
  fi
  echo "  done: description $(gh api "repos/$R" --jq '.description // "-"' | head -c 60), topics $(gh api "repos/$R/topics" --jq '.names | join(",")')"
fi

[ -n "$PIC" ] || exit 0
ask "Upload the social preview of $R now (in the browser)?" || exit 0
DEST="${TMPDIR:-/tmp}"; DEST="${DEST%/}/$REPO-social-preview.$ext"
cp "$WORK/pic" "$DEST"
echo "  the picture: $DEST"
if command -v pbcopy >/dev/null; then printf '%s' "$DEST" | pbcopy; echo "  (its path is in the clipboard: in the file dialog press Cmd+Shift+G, then Cmd+V)"; fi
command -v open >/dev/null && [ "$(uname)" = Darwin ] && open -R "$DEST"   # shows it in Finder, to drag it in
gh browse -R "$R" --settings
echo "  In the browser: Social preview → Edit → Upload an image… → that file."
pause "  Press Enter when it is uploaded… "
custom=$(gh api graphql -f query="{ repository(owner: \"$OWNER\", name: \"$REPO\") { usesCustomOpenGraphImage } }" \
  --jq .data.repository.usesCustomOpenGraphImage 2>/dev/null || true)
if [ "$custom" = true ]; then
  echo "  done: $R has its own social preview"
  rm -f "$DEST"
else
  echo "  GitHub does not show a social preview of $R yet; the picture stays at $DEST" >&2
  exit 1
fi
