#!/usr/bin/env bash

set -euo pipefail

fail() {
  echo "$1" >&2
  exit 1
}

if [[ $# -eq 1 ]]; then
  allow_flutter_debug_network=false
elif [[ $# -eq 2 && "$2" == "--allow-flutter-debug-network" ]]; then
  allow_flutter_debug_network=true
else
  fail "Usage: check-ios-app-privacy.sh <Runner.app> [--allow-flutter-debug-network]"
fi
command -v plutil >/dev/null || fail "plutil is required for iOS privacy validation."

app_bundle="$1"
info_plist="$app_bundle/Info.plist"
[[ -d "$app_bundle" ]] || fail "iOS app bundle is missing or not a directory."
[[ -f "$info_plist" ]] || fail "iOS app bundle Info.plist is missing."

bundle_identifier="$(plutil -extract CFBundleIdentifier raw -o - "$info_plist")"
[[ "$bundle_identifier" == "com.woori.markspeak" ]] ||
  fail "iOS app bundle has an unexpected bundle identifier."

usage_keys="$(
  plutil -convert json -o - "$info_plist" |
    ruby -rjson -e 'puts JSON.parse(STDIN.read).keys.grep(/\ANS.*UsageDescription\z/).sort'
)"
if [[ -n "$usage_keys" ]]; then
  expected_debug_key="NSLocalNetworkUsageDescription"
  expected_debug_message="Allow Flutter tools on your computer to connect and debug your application. This prompt will not appear on release builds."
  actual_debug_message="$(plutil -extract NSLocalNetworkUsageDescription raw -o - "$info_plist" 2>/dev/null || true)"
  if [[ "$allow_flutter_debug_network" != true ||
        "$usage_keys" != "$expected_debug_key" ||
        "$actual_debug_message" != "$expected_debug_message" ]]; then
    fail "iOS app contains usage-description keys that require privacy review: $usage_keys"
  fi
fi

manifest_count=0
while IFS= read -r -d '' privacy_manifest; do
  tracking="$(plutil -extract NSPrivacyTracking raw -o - "$privacy_manifest")"
  collected_data="$(plutil -extract NSPrivacyCollectedDataTypes json -o - "$privacy_manifest")"
  tracking_domains="$(plutil -extract NSPrivacyTrackingDomains json -o - "$privacy_manifest")"
  [[ "$tracking" == "false" ]] || fail "iOS privacy manifest enables tracking: $privacy_manifest"
  [[ "$collected_data" == "[]" ]] || fail "iOS privacy manifest declares collected data: $privacy_manifest"
  [[ "$tracking_domains" == "[]" ]] || fail "iOS privacy manifest declares tracking domains: $privacy_manifest"
  manifest_count=$((manifest_count + 1))
done < <(find "$app_bundle" -type f -name PrivacyInfo.xcprivacy -print0)

(( manifest_count > 0 )) || fail "iOS app bundle contains no privacy manifests to audit."

echo "iOS app privacy contracts passed for $manifest_count manifests."
