#!/usr/bin/env bash
# Tests scripts/set-repo-variables.sh against a fake gh that keeps the variables in a file.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
export STORE="$WORK/store" LOG="$WORK/log"
mkdir "$WORK/bin"
cat > "$WORK/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$1 $2" in
  "api user") echo krm-demo ;;
  "api repos/krm-demo/some-repo/actions/variables"*) cat "$STORE" ;;
  "variable set")
    [ "$3" != "${REFUSE:-}" ] || exit 1
    [ "$4 $6 $7" = "--body --repo krm-demo/some-repo" ] || { echo "unexpected: $*" >&2; exit 9; }
    echo "$3 $5" >> "$LOG"
    { grep -v "^$3 " "$STORE" || true; echo "$3 $5"; } > "$STORE.new" && mv "$STORE.new" "$STORE" ;;
  *) echo "not found: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$WORK/bin/gh"
PATH="$WORK/bin:$PATH"
BOX='   plans-start: some line before
============================== READY ==============================
GCP_PROJECT_ID      my-project
GCP_PROJECT_NUMBER  123456789012
GCP_VM_ACCOUNT_ID   109876543210987654321
===================================================================
None of the three is a secret.'

check() {   # <what> <expected exit code> <expected log> <variables before> <arguments …>; the answer is y
  local what=$1 code=$2 log=$3 rc=0
  printf '%s' "$4" > "$STORE"; : > "$LOG"; shift 4
  echo y | scripts/set-repo-variables.sh "$@" > "$WORK/out" 2>&1 || rc=$?
  if [ "$rc" != "$code" ] || [ "$(cat "$LOG")" != "$log" ]; then
    echo "FAILED: $what (exit $rc, expected $code)"; cat "$WORK/out" "$LOG"; exit 1
  fi
  echo "ok: $what"
}

if (: < /dev/tty) 2>/dev/null; then echo "run it without a terminal (setsid -w $0): the question would wait for you" >&2; exit 2; fi
echo "$BOX" > "$WORK/box"
check "the box, the project last" 0 "GCP_PROJECT_NUMBER 123456789012
GCP_VM_ACCOUNT_ID 109876543210987654321
GCP_PROJECT_ID my-project" "" some-repo --file "$WORK/box"
check "only what is different" 0 "GCP_PROJECT_ID my-project" "GCP_PROJECT_ID old
GCP_PROJECT_NUMBER 123456789012
GCP_VM_ACCOUNT_ID 109876543210987654321
" krm-demo/some-repo --file "$WORK/box"
check "nothing to do" 0 "" "A 1
" some-repo A=1
check "named, with blanks and another last one" 0 "B two words
A 1" "" some-repo --last A A=1 "B=two words"
check "no secret" 2 "" "" some-repo DEPLOY_TOKEN=x
check "no text without variables" 2 "" "" some-repo --file README.md
check "another repository" 1 "" "" other-repo A=1
REFUSE=GCP_VM_ACCOUNT_ID check "the project is not set after a failure" 1 "GCP_PROJECT_NUMBER 123456789012" "" some-repo --file "$WORK/box"

: > "$STORE"; : > "$LOG"
printf '%s\n' "$BOX" | sed '$d' | { cat; echo n; } | scripts/set-repo-variables.sh some-repo > /dev/null && { echo "FAILED: n"; exit 1; }
[ ! -s "$LOG" ] || { echo "FAILED: set in spite of n"; exit 1; }
echo "ok: the box from standard input, and n changes nothing"
echo "all tests of the variables passed"
