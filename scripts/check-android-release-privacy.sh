#!/usr/bin/env bash

set -euo pipefail

fail() {
  echo "$1" >&2
  exit 1
}

[[ $# -eq 1 ]] || fail "Usage: check-android-release-privacy.sh <merged-release-manifest>"

manifest_path="$1"
[[ -f "$manifest_path" ]] || fail "Merged Android release manifest is missing or not a regular file."
[[ -s "$manifest_path" ]] || fail "Merged Android release manifest is empty."

manifest_contents="$(tr '\r\n' '  ' <"$manifest_path")"

grep -Eq 'package[[:space:]]*=[[:space:]]*"com\.woori\.markspeak"' <<<"$manifest_contents" ||
  fail "Merged Android release manifest has an unexpected package identifier."

while IFS= read -r cleartext_attribute; do
  compact_attribute="$(tr -d '[:space:]' <<<"$cleartext_attribute")"
  cleartext_value="${compact_attribute#*=\"}"
  cleartext_value="${cleartext_value%\"}"
  if [[ "$cleartext_value" != "false" ]]; then
    fail "Android release manifest does not explicitly disable configured cleartext traffic."
  fi
done < <(
  grep -Eo 'android:usesCleartextTraffic[[:space:]]*=[[:space:]]*"[^"]+"' \
    <<<"$manifest_contents" || true
)

if grep -Eq 'android:networkSecurityConfig[[:space:]]*=' <<<"$manifest_contents"; then
  fail "Android release manifest adds a network security configuration that requires privacy review."
fi

allowed_permission="com.woori.markspeak.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"
permission_count=0
while IFS= read -r permission_element; do
  compact_permission="$(tr -d '[:space:]' <<<"$permission_element")"
  permission_name="${compact_permission#*android:name=\"}"
  permission_name="${permission_name%%\"*}"
  [[ -n "$permission_name" ]] || fail "Could not parse an Android release permission."
  if [[ "$permission_name" != "$allowed_permission" ]]; then
    fail "Android release permission requires privacy review: $permission_name"
  fi
  permission_count=$((permission_count + 1))
done < <(
  grep -Eo '<uses-permission[^>]*android:name[[:space:]]*=[[:space:]]*"[^"]+"' \
    <<<"$manifest_contents" || true
)

[[ $permission_count -eq 1 ]] ||
  fail "Android release manifest must contain only the app-scoped dynamic receiver permission."

echo "Android release privacy manifest contract passed."
