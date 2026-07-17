#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
checker="$repository_root/scripts/check-artifact-size.sh"
android_checker="$repository_root/scripts/check-android-artifact-size.sh"
fixture_directory="$(mktemp -d)"
fixture="$fixture_directory/artifact.aab"
empty_fixture="$fixture_directory/empty.aab"
output_file="$fixture_directory/output.txt"

cleanup() {
  for fixture_file in "$fixture" "$empty_fixture" "$output_file"; do
    if [[ -e "$fixture_file" ]]; then
      /bin/unlink "$fixture_file"
    fi
  done
  rmdir "$fixture_directory"
}
trap cleanup EXIT

printf '12345' >"$fixture"
: >"$empty_fixture"

expect_success() {
  "$checker" "$@" >"$output_file"
}

expect_failure() {
  if "$checker" "$@" >"$output_file" 2>&1; then
    echo "Expected artifact size validation to fail: $*" >&2
    exit 1
  fi
}

expect_success "$fixture" 5 0 "Test artifact"
expect_success "$fixture" 4 1 "Test artifact"
expect_success "$fixture" 6 0 "Test artifact"
expect_failure "$fixture" 4 0 "Test artifact"
expect_failure "$empty_fixture" 1 0 "Test artifact"
expect_failure "$fixture" invalid 0 "Test artifact"
expect_failure "$fixture" 5 -1 "Test artifact"
expect_failure "$fixture_directory/missing.aab" 5 0 "Test artifact"

"$android_checker" "$fixture" >"$output_file"
grep -Fq 'baseline 52133909, maximum 57376789' "$output_file"

echo "Artifact size budget tests passed."
