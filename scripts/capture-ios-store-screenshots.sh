#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repository_root="$(cd "$script_dir/.." && pwd)"
app_root="$repository_root/app"
output_directory="$repository_root/store/screenshots/ios-6.9"
simulator_name="${MARKSPEAK_IOS_SCREENSHOT_DEVICE:-iPhone 17 Pro Max}"
flutter_command="${FLUTTER_BIN:-flutter}"

if ! command -v "$flutter_command" >/dev/null 2>&1 && [[ ! -x "$flutter_command" ]]; then
  echo "Flutter executable was not found: $flutter_command" >&2
  exit 1
fi

simulator_id="$(
  xcrun simctl list devices available -j |
    ruby -rjson -e '
      expected_name = ARGV.fetch(0)
      devices = JSON.parse(STDIN.read).fetch("devices").values.flatten
      match = devices.find do |device|
        device["isAvailable"] && device.fetch("name", "") == expected_name
      end
      print match.fetch("udid") if match
    ' "$simulator_name"
)"

if [[ -z "$simulator_id" ]]; then
  echo "No available iOS Simulator named '$simulator_name' was found." >&2
  exit 1
fi

clear_status_bar() {
  xcrun simctl status_bar "$simulator_id" clear >/dev/null 2>&1 || true
}
trap clear_status_bar EXIT

xcrun simctl boot "$simulator_id" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$simulator_id" -b
xcrun simctl ui "$simulator_id" appearance light
xcrun simctl status_bar "$simulator_id" override \
  --time 9:41 \
  --batteryState charged \
  --batteryLevel 100 \
  --wifiBars 3 \
  --cellularBars 4

mkdir -p "$output_directory"
(
  cd "$app_root"
  MARKSPEAK_SCREENSHOT_OUTPUT_DIR="$output_directory" \
    "$flutter_command" drive \
      --driver=test_driver/store_screenshot_driver.dart \
      --target=integration_test/store_screenshot_test.dart \
      -d "$simulator_id"
)

screenshot_paths=(
  "$output_directory/01-empty-library.png"
  "$output_directory/02-document-library.png"
  "$output_directory/03-markdown-reader.png"
  "$output_directory/04-reading-settings.png"
  "$output_directory/05-privacy-and-support.png"
)

swift "$repository_root/scripts/normalize-store-screenshots.swift" \
  "${screenshot_paths[@]}"
ruby "$repository_root/scripts/test-store-screenshots.rb"

echo "Captured iOS store screenshot candidates in $output_directory"
