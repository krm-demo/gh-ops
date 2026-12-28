#!/usr/bin/env bash
# Sets variables of GitHub Actions in one repository (Settings → Secrets and variables → Actions → Variables), without
# the clicking. Paste what another script printed for you, lines like "GCP_PROJECT_ID  my-project"; lines of another
# form are left out, and the reading ends with the closing line of a box (=====) or with Ctrl+D. Or name them yourself.
#
#   set-repo-variables.sh <repo> [--owner <user or org>] [--file <text>] [--last <NAME>] [<NAME>=<value> ...]
#
# Shows the old and the new values first and asks. GCP_PROJECT_ID (or the --last one) is set after all others: a workflow
# that waits for it then finds the rest. Variables are readable by everybody who may read the workflow's logs, so a name
# that sounds like a secret is refused (that is what "gh secret set" is for). Works with the bash 3.2 of macOS.
set -euo pipefail
has_terminal() { (: < /dev/tty) 2>/dev/null; }
ask() {   # a yes/no question on the terminal, also when this script came through a pipe or bash <(...)
  local ok=""
  if has_terminal; then read -r -p "$1 [y/N] " ok < /dev/tty || true; else read -r -p "$1 [y/N] " ok || true; fi
  [ "$ok" = y ]
}

OWNER=""; REPO=""; FILE=""; LAST=GCP_PROJECT_ID; NEW=""; NL=$'\n'
add() { NEW="$NEW$1 $2$NL"; }
while [ $# -gt 0 ]; do
  case "$1" in
    --owner) OWNER=$2; shift 2 ;;
    --file) FILE=$2; shift 2 ;;
    --last) LAST=$2; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *=*) add "${1%%=*}" "${1#*=}"; shift ;;
    *) [ -z "$REPO" ] || { echo "one repository only: $REPO, $1" >&2; exit 2; }; REPO=$1; shift ;;
  esac
done
[ -n "$REPO" ] || { echo "which repository? set-repo-variables.sh <repo> …" >&2; exit 2; }
case "$REPO" in */*) OWNER=${REPO%%/*}; REPO=${REPO#*/} ;; esac
OWNER=${OWNER:-$(gh api user --jq .login)}

read_box() {   # NAME value, one pair a line
  local line name value more open=""
  while read -r line || [ -n "$line" ]; do
    line=${line%$'\r'}
    case "$line" in
      ====*[A-Za-z]*) open=1; continue ;;                         # ===== READY =====
      ====*) [ -z "$open" ] || break; open=1; continue ;;
    esac
    read -r name value more <<< "$line" || true
    if [[ "$name" =~ ^[A-Z][A-Z0-9_]*$ ]] && [ -n "$value" ] && [ -z "$more" ]; then add "$name" "$value"; fi
  done
}
if [ -n "$FILE" ]; then read_box < "$FILE"
elif [ -z "$NEW" ] && has_terminal; then
  echo "Paste the lines with the names and the values, then press Enter (without a closing line of ===: Ctrl+D):"
  read_box < /dev/tty
  while read -r -t 1 _ < /dev/tty; do :; done                      # what was pasted after the box must not answer the question
elif [ -z "$NEW" ]; then read_box
fi
[ -n "$NEW" ] || { echo "no line of the form NAME value" >&2; exit 2; }
if printf '%s' "$NEW" | cut -d' ' -f1 | grep -vE '^[A-Za-z_][A-Za-z0-9_]*$'; then echo "not a name of a variable" >&2; exit 2; fi
if printf '%s' "$NEW" | cut -d' ' -f1 | grep -iE '(^|_)(TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIALS|KEY)$'; then
  echo "that sounds like a secret, and variables are no place for one: gh secret set <NAME> --repo $OWNER/$REPO" >&2; exit 2
fi
if printf '%s' "$NEW" | cut -d' ' -f1 | sort | uniq -d | grep .; then echo "named twice" >&2; exit 2; fi
NEW=$(printf '%s' "$NEW" | awk -v last="$LAST" '$1 == last { l = $0; next } { print } END { if (l != "") print l }')

now() { gh api "repos/$OWNER/$REPO/actions/variables?per_page=30" --paginate --jq '.variables[] | "\(.name) \(.value)"'; }
OLD=$(now) || { echo "the variables of $OWNER/$REPO cannot be read: is the name right, and may this gh login change them?" >&2; exit 1; }
value_of() { awk -v n="$1" 'toupper($1) == toupper(n) { sub(/^[^ ]* /, ""); print; exit }' <<< "$2"; }
is_there() { grep -qi "^$1 " <<< "$2"; }

echo "== variables of $OWNER/$REPO"
CHANGE=""; COUNT=0
while read -r name value; do
  if ! is_there "$name" "$OLD"; then printf '  %-28s %s (new)\n' "$name" "$value"
  elif [ "$(value_of "$name" "$OLD")" = "$value" ]; then printf '  %-28s %s (no change)\n' "$name" "$value"; continue
  else printf '  %-28s %s → %s\n' "$name" "$(value_of "$name" "$OLD")" "$value"
  fi
  CHANGE="$CHANGE$name $value$NL"; COUNT=$((COUNT + 1))
done <<< "$NEW"
[ $COUNT -gt 0 ] || { echo "nothing to change"; exit 0; }

ask "Set $COUNT of them, in this order?" || exit 1
while read -r name value; do
  # stop at the first that fails: the last one may switch something on
  gh variable set "$name" --body "$value" --repo "$OWNER/$REPO" < /dev/null || { echo "  could not set $name; the ones after it were not touched" >&2; exit 1; }
done <<< "${CHANGE%"$NL"}"
OLD=$(now)
while read -r name value; do
  [ "$(value_of "$name" "$OLD")" = "$value" ] || { echo "  $name is not as it should be" >&2; exit 1; }
  echo "  done: $name"
done <<< "${CHANGE%"$NL"}"
