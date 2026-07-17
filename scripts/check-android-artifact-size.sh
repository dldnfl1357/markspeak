#!/usr/bin/env bash

set -euo pipefail

fail() {
  echo "$1" >&2
  exit 1
}

[[ $# -eq 1 ]] || fail "Usage: check-android-artifact-size.sh <release-aab>"

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec "$repository_root/scripts/check-artifact-size.sh" \
  "$1" \
  52133909 \
  5242880 \
  "Android release AAB"
