#!/usr/bin/env bash

set -euo pipefail

fail() {
  echo "$1" >&2
  exit 1
}

validate_tag() {
  local tag="$1"
  [[ "$tag" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] ||
    fail "Release tag must be stable SemVer in the form vMAJOR.MINOR.PATCH."
}

validate_build_number() {
  local name="$1"
  local value="$2"
  [[ "$value" =~ ^[1-9][0-9]*$ ]] || fail "$name must be a positive decimal integer."
  (( ${#value} <= 10 )) || fail "$name exceeds the store-supported range."
  (( 10#$value <= 2100000000 )) || fail "$name exceeds the store-supported range."
}

validate_rollout() {
  local rollout="$1"
  [[ "$rollout" =~ ^(0\.[0-9]*[1-9][0-9]*|1(\.0+)?)$ ]] ||
    fail "Android rollout must be greater than 0 and at most 1."
}

mode="${1:-}"
case "$mode" in
  beta)
    [[ $# -eq 3 ]] || fail "Usage: release-contract.sh beta <tag> <build-number>"
    tag="$2"
    build_number="$3"
    validate_tag "$tag"
    validate_build_number "Build number" "$build_number"
    printf 'release_tag=%s\n' "$tag"
    printf 'version=%s\n' "${tag#v}"
    printf 'build_number=%s\n' "$build_number"
    ;;
  production)
    [[ $# -eq 6 ]] ||
      fail "Usage: release-contract.sh production <tag> <android-version-code> <ios-build-number> <rollout> <confirmation>"
    tag="$2"
    android_version_code="$3"
    ios_build_number="$4"
    rollout="$5"
    confirmation="$6"
    validate_tag "$tag"
    validate_build_number "Android version code" "$android_version_code"
    validate_build_number "iOS build number" "$ios_build_number"
    validate_rollout "$rollout"
    [[ "$confirmation" == "PROMOTE $tag" ]] ||
      fail "Confirmation must exactly match PROMOTE <release-tag>."
    printf 'release_tag=%s\n' "$tag"
    printf 'version=%s\n' "${tag#v}"
    printf 'android_version_code=%s\n' "$android_version_code"
    printf 'ios_build_number=%s\n' "$ios_build_number"
    printf 'android_rollout=%s\n' "$rollout"
    ;;
  *)
    fail "Usage: release-contract.sh <beta|production> ..."
    ;;
esac
