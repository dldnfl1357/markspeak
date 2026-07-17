#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
checker="$repository_root/scripts/check-ios-app-privacy.sh"
fixture_directory="$(mktemp -d)"
app_bundle="$fixture_directory/Runner.app"
privacy_bundle="$app_bundle/Test.bundle"
info_plist="$app_bundle/Info.plist"
privacy_manifest="$privacy_bundle/PrivacyInfo.xcprivacy"
output_file="$fixture_directory/output.txt"

cleanup() {
  for fixture_file in "$info_plist" "$privacy_manifest" "$output_file"; do
    if [[ -e "$fixture_file" ]]; then
      /bin/unlink "$fixture_file"
    fi
  done
  rmdir "$privacy_bundle" "$app_bundle" "$fixture_directory"
}
trap cleanup EXIT

mkdir -p "$privacy_bundle"

reset_fixtures() {
  if [[ -e "$info_plist" ]]; then
    /bin/unlink "$info_plist"
  fi
  if [[ -e "$privacy_manifest" ]]; then
    /bin/unlink "$privacy_manifest"
  fi
  plutil -create xml1 "$info_plist"
  plutil -insert CFBundleIdentifier -string com.woori.markspeak "$info_plist"
  plutil -create xml1 "$privacy_manifest"
  plutil -insert NSPrivacyTracking -bool false "$privacy_manifest"
  plutil -insert NSPrivacyCollectedDataTypes -json '[]' "$privacy_manifest"
  plutil -insert NSPrivacyTrackingDomains -json '[]' "$privacy_manifest"
}

expect_success() {
  "$checker" "$@" >"$output_file"
}

expect_failure() {
  if "$checker" "$@" >"$output_file" 2>&1; then
    echo "Expected iOS app privacy validation to fail: $*" >&2
    exit 1
  fi
}

reset_fixtures
expect_success "$app_bundle"

plutil -replace NSPrivacyTracking -bool true "$privacy_manifest"
expect_failure "$app_bundle"

reset_fixtures
plutil -replace NSPrivacyCollectedDataTypes -json '[{"NSPrivacyCollectedDataType":"NSPrivacyCollectedDataTypeEmailAddress"}]' "$privacy_manifest"
expect_failure "$app_bundle"

reset_fixtures
plutil -replace NSPrivacyTrackingDomains -json '["tracking.example"]' "$privacy_manifest"
expect_failure "$app_bundle"

reset_fixtures
plutil -insert NSUserTrackingUsageDescription -string tracking "$info_plist"
expect_failure "$app_bundle"

reset_fixtures
plutil -insert NSLocalNetworkUsageDescription \
  -string "Allow Flutter tools on your computer to connect and debug your application. This prompt will not appear on release builds." \
  "$info_plist"
expect_failure "$app_bundle"
expect_success "$app_bundle" --allow-flutter-debug-network

reset_fixtures
plutil -insert NSLocalNetworkUsageDescription -string "Unexpected debug network access" "$info_plist"
expect_failure "$app_bundle" --allow-flutter-debug-network

reset_fixtures
/bin/unlink "$privacy_manifest"
expect_failure "$app_bundle"

reset_fixtures
plutil -replace CFBundleIdentifier -string com.example.wrong "$info_plist"
expect_failure "$app_bundle"

echo "iOS app privacy contract tests passed."
