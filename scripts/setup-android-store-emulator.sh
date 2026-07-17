#!/usr/bin/env bash

set -euo pipefail

avd_name="${MARKSPEAK_ANDROID_SCREENSHOT_AVD:-markspeak_store_api35}"
image_package="system-images;android-35;google_apis;arm64-v8a"
device_profile="pixel_2"
sdkmanager_command="${SDKMANAGER_BIN:-sdkmanager}"
avdmanager_command="${AVDMANAGER_BIN:-avdmanager}"

if ! sdkmanager_path="$(command -v "$sdkmanager_command" 2>/dev/null)"; then
  echo "Android sdkmanager was not found: $sdkmanager_command" >&2
  exit 1
fi
if ! avdmanager_path="$(command -v "$avdmanager_command" 2>/dev/null)"; then
  echo "Android avdmanager was not found: $avdmanager_command" >&2
  exit 1
fi

if [[ -n "${MARKSPEAK_ANDROID_SDK_ROOT:-}" ]]; then
  android_sdk_root="$MARKSPEAK_ANDROID_SDK_ROOT"
elif [[ -n "${ANDROID_SDK_ROOT:-}" ]]; then
  android_sdk_root="$ANDROID_SDK_ROOT"
elif [[ -n "${ANDROID_HOME:-}" ]]; then
  android_sdk_root="$ANDROID_HOME"
else
  resolved_sdkmanager="$(ruby -e 'puts File.realpath(ARGV.fetch(0))' "$sdkmanager_path")"
  android_sdk_root="$(cd "$(dirname "$resolved_sdkmanager")/../../.." && pwd)"
fi

image_directory="$android_sdk_root/system-images/android-35/google_apis/arm64-v8a"
emulator_command="$android_sdk_root/emulator/emulator"

if [[ ! -f "$image_directory/package.xml" || ! -x "$emulator_command" ]]; then
  "$sdkmanager_path" --sdk_root="$android_sdk_root" "emulator" "$image_package"
fi

if [[ ! -f "$image_directory/package.xml" ]]; then
  echo "Android screenshot system image was not installed: $image_package" >&2
  exit 1
fi
if [[ ! -x "$emulator_command" ]]; then
  echo "Android emulator executable was not installed under $android_sdk_root" >&2
  exit 1
fi

avd_exists=false
while IFS= read -r candidate; do
  if [[ "$candidate" == "$avd_name" ]]; then
    avd_exists=true
    break
  fi
done < <("$emulator_command" -list-avds)

if [[ "$avd_exists" == false ]]; then
  printf 'no\n' |
    ANDROID_SDK_ROOT="$android_sdk_root" "$avdmanager_path" create avd \
      --name "$avd_name" \
      --package "$image_package" \
      --device "$device_profile"
fi

avd_details="$(ANDROID_SDK_ROOT="$android_sdk_root" "$avdmanager_path" list avd)"
if ! ruby -e '
  expected_name, expected_device = ARGV
  blocks = STDIN.read.split(/^---------\s*$/)
  block = blocks.find { |candidate| candidate.match?(/^\s*Name:\s+#{Regexp.escape(expected_name)}\s*$/) }
  valid = block &&
    block.match?(/^\s*Device:\s+#{Regexp.escape(expected_device)}(?:\s|$)/) &&
    block.include?("google_apis/arm64-v8a") &&
    block.include?("Android 15.0")
  exit(valid ? 0 : 1)
' "$avd_name" "$device_profile" <<<"$avd_details"; then
  echo "Existing AVD '$avd_name' does not match the Android 15 Pixel 2 screenshot profile." >&2
  exit 1
fi

echo "Android store screenshot emulator is ready."
echo "AVD: $avd_name"
echo "Image: $image_package"
echo "SDK root: $android_sdk_root"
