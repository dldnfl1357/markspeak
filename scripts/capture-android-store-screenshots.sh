#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repository_root="$(cd "$script_dir/.." && pwd)"
app_root="$repository_root/app"
output_directory="$repository_root/store/screenshots/android-phone"
avd_name="${MARKSPEAK_ANDROID_SCREENSHOT_AVD:-markspeak_store_api35}"
device_id="${MARKSPEAK_ANDROID_SCREENSHOT_DEVICE:-emulator-5554}"
flutter_command="${FLUTTER_BIN:-flutter}"

if ! command -v "$flutter_command" >/dev/null 2>&1 && [[ ! -x "$flutter_command" ]]; then
  echo "Flutter executable was not found: $flutter_command" >&2
  exit 1
fi
if [[ ! "$device_id" =~ ^emulator-[0-9]+$ ]]; then
  echo "Android store screenshot device must be an emulator serial: $device_id" >&2
  exit 1
fi

if [[ -n "${MARKSPEAK_ANDROID_SDK_ROOT:-}" ]]; then
  android_sdk_root="$MARKSPEAK_ANDROID_SDK_ROOT"
elif [[ -n "${ANDROID_SDK_ROOT:-}" ]]; then
  android_sdk_root="$ANDROID_SDK_ROOT"
elif [[ -n "${ANDROID_HOME:-}" ]]; then
  android_sdk_root="$ANDROID_HOME"
elif sdkmanager_path="$(command -v sdkmanager 2>/dev/null)"; then
  resolved_sdkmanager="$(ruby -e 'puts File.realpath(ARGV.fetch(0))' "$sdkmanager_path")"
  android_sdk_root="$(cd "$(dirname "$resolved_sdkmanager")/../../.." && pwd)"
else
  echo "Set MARKSPEAK_ANDROID_SDK_ROOT or install Android command-line tools." >&2
  exit 1
fi

adb_command="$android_sdk_root/platform-tools/adb"
emulator_command="$android_sdk_root/emulator/emulator"
if [[ ! -x "$adb_command" || ! -x "$emulator_command" ]]; then
  echo "Android platform-tools or emulator is missing under $android_sdk_root" >&2
  exit 1
fi

emulator_pid=""
emulator_log=""
drive_log=""
started_emulator=false

cleanup() {
  set +e
  if [[ -n "$drive_log" && -f "$drive_log" ]]; then
    /bin/unlink "$drive_log"
  fi
  if [[ "$started_emulator" == true ]]; then
    "$adb_command" -s "$device_id" emu kill >/dev/null 2>&1
    if [[ -n "$emulator_pid" ]]; then
      wait "$emulator_pid" >/dev/null 2>&1
    fi
  fi
  if [[ -n "$emulator_log" && -f "$emulator_log" ]]; then
    /bin/unlink "$emulator_log"
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

device_state="$("$adb_command" -s "$device_id" get-state 2>/dev/null || true)"
if [[ "$device_state" != "device" ]]; then
  avd_found=false
  while IFS= read -r candidate; do
    if [[ "$candidate" == "$avd_name" ]]; then
      avd_found=true
      break
    fi
  done < <("$emulator_command" -list-avds)
  if [[ "$avd_found" == false ]]; then
    echo "Android screenshot AVD '$avd_name' is missing. Run scripts/setup-android-store-emulator.sh." >&2
    exit 1
  fi

  emulator_port="${device_id#emulator-}"
  emulator_log="$(mktemp /tmp/markspeak-android-emulator.XXXXXX)"
  "$emulator_command" \
    -avd "$avd_name" \
    -port "$emulator_port" \
    -no-window \
    -no-audio \
    -no-boot-anim \
    -no-snapshot \
    -gpu swiftshader_indirect \
    -camera-back none \
    -camera-front none \
    >"$emulator_log" 2>&1 &
  emulator_pid=$!
  started_emulator=true
fi

"$adb_command" -s "$device_id" wait-for-device
boot_state=""
for _ in {1..180}; do
  boot_state="$("$adb_command" -s "$device_id" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"
  if [[ "$boot_state" == "1" ]]; then
    break
  fi
  sleep 1
done
if [[ "$boot_state" != "1" ]]; then
  echo "Android screenshot emulator did not finish booting." >&2
  if [[ -n "$emulator_log" && -f "$emulator_log" ]]; then
    sed -n '1,240p' "$emulator_log" >&2
  fi
  exit 1
fi

running_avd="$("$adb_command" -s "$device_id" emu avd name 2>/dev/null | sed -n '1p' | tr -d '\r')"
if [[ "$running_avd" != "$avd_name" ]]; then
  echo "Device '$device_id' runs '$running_avd', expected '$avd_name'." >&2
  exit 1
fi

"$adb_command" -s "$device_id" shell wm size 1080x1920 >/dev/null
"$adb_command" -s "$device_id" shell wm density 420 >/dev/null
"$adb_command" -s "$device_id" shell settings put global window_animation_scale 0
"$adb_command" -s "$device_id" shell settings put global transition_animation_scale 0
"$adb_command" -s "$device_id" shell settings put global animator_duration_scale 0
"$adb_command" -s "$device_id" shell settings put system font_scale 1.0
"$adb_command" -s "$device_id" shell settings put system time_12_24 24
"$adb_command" -s "$device_id" shell cmd alarm set-timezone Asia/Seoul
"$adb_command" -s "$device_id" shell cmd uimode night no >/dev/null
"$adb_command" -s "$device_id" shell dumpsys battery set level 100
"$adb_command" -s "$device_id" shell dumpsys battery set status 2
"$adb_command" -s "$device_id" shell input keyevent 82

display_size="$("$adb_command" -s "$device_id" shell wm size | tr -d '\r')"
display_density="$("$adb_command" -s "$device_id" shell wm density | tr -d '\r')"
android_release="$("$adb_command" -s "$device_id" shell getprop ro.build.version.release | tr -d '\r')"
android_sdk="$("$adb_command" -s "$device_id" shell getprop ro.build.version.sdk | tr -d '\r')"
android_abi="$("$adb_command" -s "$device_id" shell getprop ro.product.cpu.abi | tr -d '\r')"
android_timezone="$("$adb_command" -s "$device_id" shell getprop persist.sys.timezone | tr -d '\r')"
if [[ "$display_size" != *"1080x1920"* || "$display_density" != *"420"* ]]; then
  echo "Android screenshot emulator has an unexpected display: $display_size; $display_density" >&2
  exit 1
fi
if [[ "$android_release" != "15" || "$android_sdk" != "35" || "$android_abi" != "arm64-v8a" ]]; then
  echo "Android screenshot emulator must run Android 15/API 35 arm64-v8a; found release=$android_release sdk=$android_sdk abi=$android_abi." >&2
  exit 1
fi
if [[ "$android_timezone" != "Asia/Seoul" ]]; then
  echo "Android screenshot emulator timezone must be Asia/Seoul, found $android_timezone." >&2
  exit 1
fi

mkdir -p "$output_directory"
drive_log="$(mktemp /tmp/markspeak-android-drive.XXXXXX)"
if ! (
  cd "$app_root"
  ANDROID_SDK_ROOT="$android_sdk_root" \
  ANDROID_HOME="$android_sdk_root" \
  MARKSPEAK_SCREENSHOT_OUTPUT_DIR="$output_directory" \
    "$flutter_command" drive \
      --driver=test_driver/store_screenshot_driver.dart \
      --target=integration_test/store_screenshot_test.dart \
      -d "$device_id"
) >"$drive_log" 2>&1; then
  sed -n '1,320p' "$drive_log" >&2
  exit 1
fi
/bin/unlink "$drive_log"
drive_log=""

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

echo "Captured Android store screenshot candidates in $output_directory"
