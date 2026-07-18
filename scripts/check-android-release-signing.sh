#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
android_directory="$repository_root/app/android"
app_directory="$repository_root/app"
properties_file="$android_directory/key.properties"

if [[ -e "$properties_file" ]]; then
  echo "Refusing to run the fail-closed check while app/android/key.properties exists." >&2
  exit 2
fi

if [[ -n "${ANDROID_KEYSTORE_PATH:-}" ||
      -n "${ANDROID_KEYSTORE_PASSWORD:-}" ||
      -n "${ANDROID_KEY_ALIAS:-}" ||
      -n "${ANDROID_KEY_PASSWORD:-}" ]]; then
  echo "Refusing to run the fail-closed check while Android signing variables are set." >&2
  exit 2
fi

build_log="$(mktemp)"
trap 'rm -f "$build_log"' EXIT

set +e
(
  cd "$app_directory"
  flutter build appbundle --release --no-pub
) >"$build_log" 2>&1
build_status=$?
set -e

if [[ $build_status -eq 0 ]]; then
  echo "Release build unexpectedly succeeded without signing material." >&2
  exit 1
fi

expected_message="Release signing is not configured:"
if ! grep -Fq "$expected_message" "$build_log"; then
  echo "Release build failed for an unexpected reason:" >&2
  sed -n '1,220p' "$build_log" >&2
  exit 1
fi

echo "Release build correctly rejected missing signing material."
