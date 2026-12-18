#!/usr/bin/env bash
# Tests scripts/upload-maven-to-github-packages.sh against a fake GitHub Packages (tests/fake_packages.py).
set -euo pipefail
cd "$(dirname "$0")/.."
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"; [ -n "${SERVER:-}" ] && kill "$SERVER" 2>/dev/null || true' EXIT
PORT=${PORT:-8899}

stage="$WORK/stage"
mkdir -p "$stage/io/x/a/1.0" "$stage/io/x/b/1.0"
for f in a-1.0.jar a-1.0.jar.asc a-1.0.jar.sha1 a-1.0.module a-1.0.pom a-1.0.pom.asc; do echo "$f" > "$stage/io/x/a/1.0/$f"; done
echo meta > "$stage/io/x/a/maven-metadata.xml"
for f in b-1.0.jar b-1.0.pom; do echo "$f" > "$stage/io/x/b/1.0/$f"; done

run() {   # <scenario JSON> <expected exit code> <expected PUT log>
  SC="$1" LOG="$WORK/log" python3 tests/fake_packages.py "$PORT" & SERVER=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "http://127.0.0.1:$PORT/" && break; sleep 0.3; done
  rc=0
  GITHUB_PACKAGES_URL="http://127.0.0.1:$PORT" GITHUB_PACKAGES_TOKEN=t UPLOAD_FIRST_WAIT=1 UPLOAD_MAX_WAIT=2 \
    UPLOAD_ATTEMPTS=4 scripts/upload-maven-to-github-packages.sh "$stage" > "$WORK/out" 2>&1 || rc=$?
  curl -s -X POST "http://127.0.0.1:$PORT/" > /dev/null
  kill "$SERVER"; wait "$SERVER" 2>/dev/null || true; SERVER=""
  if [ "$rc" != "$2" ] || ! diff -u <(printf '%s\n' "$3") "$WORK/log" > "$WORK/diff"; then
    echo "FAILED: $1 (exit $rc, expected $2)"; cat "$WORK/out" "$WORK/diff"; exit 1
  fi
  echo "ok: $1"
}

# order: artifacts, .module, .pom last, per module; maven-metadata at the end
run '{}' 0 "PUT /io/x/a/1.0/a-1.0.jar ok
PUT /io/x/a/1.0/a-1.0.jar.asc ok
PUT /io/x/a/1.0/a-1.0.jar.sha1 ok
PUT /io/x/a/1.0/a-1.0.module ok
PUT /io/x/a/1.0/a-1.0.pom ok
PUT /io/x/a/1.0/a-1.0.pom.asc ok
PUT /io/x/b/1.0/b-1.0.jar ok
PUT /io/x/b/1.0/b-1.0.pom ok
PUT /io/x/a/maven-metadata.xml ok"

# a 500 after the file landed, two 429, a dropped connection after the file landed, a 409 on metadata: all fine
run '{"/io/x/a/1.0/a-1.0.jar":["store500"],"/io/x/a/1.0/a-1.0.module":["429","429"],"/io/x/b/1.0/b-1.0.jar":["drop"],"/io/x/a/maven-metadata.xml":["other"]}' 0 "PUT /io/x/a/1.0/a-1.0.jar store500
PUT /io/x/a/1.0/a-1.0.jar ok
PUT /io/x/a/1.0/a-1.0.jar.asc ok
PUT /io/x/a/1.0/a-1.0.jar.sha1 ok
PUT /io/x/a/1.0/a-1.0.module 429
PUT /io/x/a/1.0/a-1.0.module 429
PUT /io/x/a/1.0/a-1.0.module ok
PUT /io/x/a/1.0/a-1.0.pom ok
PUT /io/x/a/1.0/a-1.0.pom.asc ok
PUT /io/x/b/1.0/b-1.0.jar drop
PUT /io/x/b/1.0/b-1.0.jar ok
PUT /io/x/b/1.0/b-1.0.pom ok
PUT /io/x/a/maven-metadata.xml other"

# other bytes already there (a partial upload of an earlier run): stop
run '{"/io/x/a/1.0/a-1.0.pom":["other"]}' 1 "PUT /io/x/a/1.0/a-1.0.jar ok
PUT /io/x/a/1.0/a-1.0.jar.asc ok
PUT /io/x/a/1.0/a-1.0.jar.sha1 ok
PUT /io/x/a/1.0/a-1.0.module ok
PUT /io/x/a/1.0/a-1.0.pom other"

# 429 on every attempt: give up with an error
run '{"/io/x/a/1.0/a-1.0.jar":["429","429","429","429"]}' 1 "PUT /io/x/a/1.0/a-1.0.jar 429
PUT /io/x/a/1.0/a-1.0.jar 429
PUT /io/x/a/1.0/a-1.0.jar 429
PUT /io/x/a/1.0/a-1.0.jar 429"
echo "all upload tests passed"
