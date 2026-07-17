#!/usr/bin/env bash

set -euo pipefail

expect_failure() {
  local expected_message="$1"
  shift
  local output_file
  output_file="$(mktemp)"
  if "$@" >"$output_file" 2>&1; then
    echo "Expected fastlane contract validation to fail: $*" >&2
    unlink "$output_file"
    exit 1
  fi
  if ! grep -Fq "$expected_message" "$output_file"; then
    echo "Fastlane failed for an unexpected reason:" >&2
    sed -n '1,180p' "$output_file" >&2
    unlink "$output_file"
    exit 1
  fi
  unlink "$output_file"
}

expect_failure \
  "Required environment variable ANDROID_AAB_PATH is missing." \
  env ANDROID_PACKAGE_NAME=com.woori.markspeak \
  bundle exec fastlane android internal

expect_failure \
  "ANDROID_PACKAGE_NAME must be com.woori.markspeak." \
  env ANDROID_PACKAGE_NAME=com.example.wrong \
  bundle exec fastlane android internal

expect_failure \
  "PLAY_ROLLOUT must be greater than 0 and at most 1." \
  env PLAY_ROLLOUT=0 \
  bundle exec fastlane android promote

artifact_directory="$(mktemp -d)"
artifact_path="$artifact_directory/test.aab"
printf 'contract-test' >"$artifact_path"
expect_failure \
  "PLAY_SERVICE_ACCOUNT_JSON must contain a JSON object." \
  env ANDROID_PACKAGE_NAME=com.woori.markspeak \
  ANDROID_AAB_PATH="$artifact_path" \
  PLAY_SERVICE_ACCOUNT_JSON='[]' \
  bundle exec fastlane android internal
unlink "$artifact_path"
rmdir "$artifact_directory"

expect_failure \
  "Required environment variable APP_STORE_CONNECT_KEY_ID is missing." \
  env IOS_BUNDLE_ID=com.woori.markspeak \
  IOS_APP_VERSION=1.0.0 \
  IOS_BUILD_NUMBER=1 \
  bundle exec fastlane ios submit_for_review

echo "Fastlane fail-closed contract tests passed."
