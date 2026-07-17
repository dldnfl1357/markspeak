#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
checker="$repository_root/scripts/check-android-release-privacy.sh"
fixture_directory="$(mktemp -d)"
manifest_fixture="$fixture_directory/AndroidManifest.xml"
output_file="$fixture_directory/output.txt"

cleanup() {
  for fixture_file in "$manifest_fixture" "$output_file"; do
    if [[ -e "$fixture_file" ]]; then
      /bin/unlink "$fixture_file"
    fi
  done
  rmdir "$fixture_directory"
}
trap cleanup EXIT

write_manifest() {
  local package_name="$1"
  local permission_name="$2"
  local cleartext_value="$3"
  local extra_permission="${4:-}"
  local network_security_config="${5:-}"
  local network_security_attribute=""
  if [[ -n "$network_security_config" ]]; then
    network_security_attribute=' android:networkSecurityConfig="'"$network_security_config"'"'
  fi
  printf '%s\n' \
    '<?xml version="1.0" encoding="utf-8"?>' \
    '<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="'"$package_name"'">' \
    '  <uses-permission' \
    '      android:name="'"$permission_name"'" />' >"$manifest_fixture"
  if [[ -n "$extra_permission" ]]; then
    printf '  <uses-permission android:name="%s" />\n' "$extra_permission" >>"$manifest_fixture"
  fi
  printf '%s\n' \
    '  <application android:usesCleartextTraffic="'"$cleartext_value"'"'"$network_security_attribute"' />' \
    '</manifest>' >>"$manifest_fixture"
}

expect_success() {
  "$checker" "$manifest_fixture" >"$output_file"
}

expect_failure() {
  if "$checker" "$manifest_fixture" >"$output_file" 2>&1; then
    echo "Expected Android release privacy validation to fail." >&2
    exit 1
  fi
}

write_manifest com.woori.markspeak com.woori.markspeak.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION false
expect_success

write_manifest com.woori.markspeak android.permission.INTERNET false
expect_failure

write_manifest com.woori.markspeak android.permission.AD_ID false
expect_failure

write_manifest \
  com.woori.markspeak \
  com.woori.markspeak.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION \
  false \
  android.permission.INTERNET
expect_failure

write_manifest com.example.wrong com.woori.markspeak.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION false
expect_failure

write_manifest com.woori.markspeak com.woori.markspeak.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION true
expect_failure

write_manifest com.woori.markspeak com.woori.markspeak.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION @bool/allow_cleartext
expect_failure

write_manifest \
  com.woori.markspeak \
  com.woori.markspeak.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION \
  false \
  '' \
  @xml/network_security_config
expect_failure

echo "Android release privacy contract tests passed."
