#!/usr/bin/env bash
# Uploads a Maven release to GitHub Packages file by file, from a local Maven repository layout (a "staging" dir),
# and survives the hiccups of maven.pkg.github.com: 429 (too many requests), 5xx, timeouts, dropped connections.
#
#   upload-maven-to-github-packages.sh <staging dir>
#
# Why not Gradle's or Maven's own upload: when an upload of a large file timed out on the client but landed on the
# server, the client's retry of the PUT got 409 Conflict (GitHub Packages never takes a file twice), and the release
# stopped half-way with some modules uploaded. Here every file is retried on its own, and a 409 is a success when the
# file that is there now has the same bytes as ours (a lost answer to an earlier attempt of this run); different bytes
# stop the release (a partial upload of an earlier run: delete-package-version.sh).
#
# The staging dir has the Maven layout of exactly what would be uploaded, signed and with checksums: with Gradle,
# a maven-publish repository at a local directory (url = layout.buildDirectory.dir("staging-deploy")) and
# ./gradlew publishAllPublicationsToStagingRepository; with Maven, mvn deploy -DaltDeploymentRepository=local::file:... Order per module: the artifacts and their signatures
# and checksums, then the .module, the .pom last (a module counts as there once its .pom is: github-packages-absent.sh);
# the maven-metadata files after all modules (GitHub Packages keeps its own; a refusal of ours is only a warning).
#
# Needs GITHUB_PACKAGES_TOKEN (in a workflow: the GITHUB_TOKEN with packages: write) and the repository the packages
# belong to: GITHUB_REPOSITORY (set in every workflow) or GITHUB_PACKAGES_URL. Optional: UPLOAD_ATTEMPTS (default 8),
# UPLOAD_MAX_WAIT (the longest pause between attempts, seconds, default 120), UPLOAD_FIRST_WAIT (default 5).
set -euo pipefail
STAGING="${1:?usage: github-packages-upload.sh <staging dir>}"
: "${GITHUB_PACKAGES_TOKEN:?not set}"
BASE="${GITHUB_PACKAGES_URL:-https://maven.pkg.github.com/${GITHUB_REPOSITORY:?set GITHUB_REPOSITORY (owner/name) or GITHUB_PACKAGES_URL}}"
ATTEMPTS="${UPLOAD_ATTEMPTS:-8}"
MAX_WAIT="${UPLOAD_MAX_WAIT:-120}"
FIRST_WAIT="${UPLOAD_FIRST_WAIT:-5}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# the wait before attempt n+1: the server's Retry-After if it gave one, else FIRST_WAIT doubling, at most MAX_WAIT
wait_before_next() {   # <attempt> <headers file>
  local after
  after=$(tr -d '\r' < "$2" 2>/dev/null | awk 'tolower($1)=="retry-after:" {print $2}' | tail -1)
  if [[ ! "$after" =~ ^[0-9]+$ ]]; then
    after=$(( FIRST_WAIT << ($1 - 1) ))
  fi
  (( after > MAX_WAIT )) && after=$MAX_WAIT
  sleep "$after"
}

# 0: the file at <path> in GitHub Packages has the same bytes as <file>; 1: it is not there or differs
same_as_there() {   # <path> <file>
  local code
  code=$(curl -s -L -o "$TMP/there" -w '%{http_code}' --max-time 600 -u "x:$GITHUB_PACKAGES_TOKEN" "$BASE/$1") || return 1
  [ "$code" = 200 ] && cmp -s "$TMP/there" "$2"
}

# uploads one file; <strict> no: a refusal is a warning (maven-metadata)
upload() {   # <path in the repository> <strict yes|no>
  local path=$1 strict=$2 file="$STAGING/$1" code n
  for (( n = 1; n <= ATTEMPTS; n++ )); do
    code=$(curl -s -o "$TMP/body" -D "$TMP/headers" -w '%{http_code}' --connect-timeout 30 --max-time 900 \
             -u "x:$GITHUB_PACKAGES_TOKEN" -T "$file" "$BASE/$path") || code=000
    case "$code" in
      200|201|202|204)
        return 0 ;;
      409)
        if same_as_there "$path" "$file"; then
          echo "  $path: already there with the same bytes (an earlier attempt landed)"
          return 0
        fi
        [ "$strict" = no ] && { echo "::warning::$path: 409 Conflict, GitHub Packages keeps its own"; return 0; }
        echo "::error::$path: 409 Conflict, and what GitHub Packages has differs from this build (a partial" \
             "upload of an earlier run?): delete this version (delete-package-version.sh) and run again"
        return 1 ;;
      000|408|429|5??)
        echo "  $path: HTTP $code, attempt $n of $ATTEMPTS"
        (( n < ATTEMPTS )) && wait_before_next "$n" "$TMP/headers" ;;
      *)
        [ "$strict" = no ] && { echo "::warning::$path: HTTP $code"; return 0; }
        echo "::error::$path: HTTP $code: $(head -c 300 "$TMP/body" 2>/dev/null)"
        return 1 ;;
    esac
  done
  [ "$strict" = no ] && { echo "::warning::$path: gave up after $ATTEMPTS attempts"; return 0; }
  echo "::error::$path: gave up after $ATTEMPTS attempts (last HTTP $code)"
  return 1
}

cd "$STAGING"
STAGING=$PWD
modules=0
files=0
while IFS= read -r pom; do
  dir=$(dirname "$pom")
  # artifacts, signatures and checksums first, then the .module, the .pom (and its own .asc and checksums) last
  while IFS= read -r f; do
    upload "${f#./}" yes
    files=$(( files + 1 ))
  done < <(find "$dir" -maxdepth 1 -type f ! -name 'maven-metadata*' |
             awk '{ k = ($0 ~ /\.pom(\.[a-z0-9]+)?$/) ? 2 : ($0 ~ /\.module(\.[a-z0-9]+)?$/) ? 1 : 0; print k "\t" $0 }' |
             sort -k1,1n -k2 | cut -f2-)
  modules=$(( modules + 1 ))
  echo "uploaded: ${dir#./}"
done < <(find . -type f -name '*.pom' | sort)

while IFS= read -r f; do
  upload "${f#./}" no
done < <(find . -type f -name 'maven-metadata*' | sort)

echo "GitHub Packages: $modules modules, $files files"
