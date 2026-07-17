#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
contract="$repository_root/scripts/release-contract.sh"

expect_success() {
  "$contract" "$@" >/dev/null
}

expect_failure() {
  if "$contract" "$@" >/dev/null 2>&1; then
    echo "Expected release contract validation to fail: $*" >&2
    exit 1
  fi
}

expect_success beta v0.1.0 1
expect_success beta v12.34.56 2100000000
expect_failure beta 1.2.3 1
expect_failure beta v01.2.3 1
expect_failure beta v1.2.3-rc.1 1
expect_failure beta v1.2.3 0
expect_failure beta v1.2.3 2100000001
expect_failure beta v1.2.3 not-a-number

expect_success production v1.2.3 42 43 0.1 "PROMOTE v1.2.3"
expect_success production v1.2.3 42 43 1.0 "PROMOTE v1.2.3"
expect_failure production v1.2.3 42 43 0 "PROMOTE v1.2.3"
expect_failure production v1.2.3 42 43 1.1 "PROMOTE v1.2.3"
expect_failure production v1.2.3 42 43 0.1 "PROMOTE v1.2.4"

echo "Release contract validation tests passed."
