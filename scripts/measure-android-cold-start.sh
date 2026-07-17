#!/usr/bin/env bash

set -euo pipefail

package_name="com.woori.markspeak"
component_name="com.woori.markspeak/.MainActivity"
expanded_component_name="com.woori.markspeak/com.woori.markspeak.MainActivity"
default_runs=5
default_target_ms=2000

fail() {
  echo "$1" >&2
  exit 1
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
  fail "Usage: measure-android-cold-start.sh <device-id> [odd-run-count]"
fi

device_id="$1"
run_count="${2:-${MARKSPEAK_COLD_START_RUNS:-$default_runs}}"
target_ms="${MARKSPEAK_COLD_START_TARGET_MS:-$default_target_ms}"
adb_candidate="${ADB_BIN:-adb}"

[[ "$device_id" =~ ^[A-Za-z0-9._:-]+$ ]] ||
  fail "Android device ID contains unsupported characters."
[[ "$run_count" =~ ^[0-9]+$ ]] ||
  fail "Cold-start run count must be an odd integer from 5 through 25."
(( 10#$run_count >= 5 && 10#$run_count <= 25 && 10#$run_count % 2 == 1 )) ||
  fail "Cold-start run count must be an odd integer from 5 through 25."
[[ "$target_ms" =~ ^[1-9][0-9]*$ ]] ||
  fail "Cold-start median target must be a positive integer in milliseconds."

if adb_path="$(command -v "$adb_candidate" 2>/dev/null)"; then
  :
elif [[ -x "$adb_candidate" ]]; then
  adb_path="$adb_candidate"
else
  fail "Android adb executable was not found: $adb_candidate"
fi

adb_device() {
  "$adb_path" -s "$device_id" "$@"
}

adb_value() {
  local value
  value="$(adb_device "$@" 2>/dev/null || true)"
  printf '%s' "${value//$'\r'/}"
}

device_state="$(adb_value get-state)"
[[ "$device_state" == "device" ]] ||
  fail "Android device is not ready for measurement."

boot_completed="$(adb_value shell getprop sys.boot_completed)"
[[ "$boot_completed" == "1" ]] ||
  fail "Android device has not completed booting."

package_path="$(adb_value shell pm path "$package_name")"
[[ "$package_path" == package:* ]] ||
  fail "Install the MarkSpeak release candidate before measuring cold start."

package_details="$(adb_value shell dumpsys package "$package_name")"
if [[ "$package_details" =~ (^|[^A-Z_])DEBUGGABLE([^A-Z_]|$) ]]; then
  fail "Debuggable builds are not valid cold-start release evidence. Install a release candidate."
fi

version_name=""
version_code=""
if [[ "$package_details" =~ versionName=([^[:space:]]+) ]]; then
  version_name="${BASH_REMATCH[1]}"
fi
if [[ "$package_details" =~ versionCode=([0-9]+) ]]; then
  version_code="${BASH_REMATCH[1]}"
fi
[[ -n "$version_name" && "$version_name" != "null" && "$version_code" =~ ^[1-9][0-9]*$ ]] ||
  fail "Unable to identify the installed MarkSpeak release version."

manufacturer="$(adb_value shell getprop ro.product.manufacturer)"
model="$(adb_value shell getprop ro.product.model)"
android_release="$(adb_value shell getprop ro.build.version.release)"
android_sdk="$(adb_value shell getprop ro.build.version.sdk)"
android_abi="$(adb_value shell getprop ro.product.cpu.abi)"
qemu_flag="$(adb_value shell getprop ro.kernel.qemu)"
[[ -n "$manufacturer" && -n "$model" && -n "$android_release" &&
  "$android_sdk" =~ ^[0-9]+$ && -n "$android_abi" ]] ||
  fail "Unable to read Android device metadata."

evidence_scope="physical_device_release_candidate"
if [[ "$qemu_flag" == "1" ]]; then
  evidence_scope="emulator_baseline_not_release_qa"
fi

measurement_started=false
cleanup() {
  if [[ "$measurement_started" == true ]]; then
    adb_device shell am force-stop "$package_name" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "Android cold-start measurement"
echo "measured_at_utc=$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
echo "evidence_scope=$evidence_scope"
echo "measurement_boundary=launcher_intent_to_activity_display_not_document_list_ready"
echo "device_manufacturer=$manufacturer"
echo "device_model=$model"
echo "android_release=$android_release"
echo "android_sdk=$android_sdk"
echo "android_abi=$android_abi"
echo "app_version_name=$version_name"
echo "app_version_code=$version_code"

measurement_started=true
times=()
for ((run = 1; run <= 10#$run_count; run++)); do
  launch_output=""
  if ! launch_output="$(
    adb_device shell am start \
      -W \
      -S \
      -a android.intent.action.MAIN \
      -c android.intent.category.LAUNCHER \
      -n "$component_name" 2>&1
  )"; then
    fail "Android cold-start run $run failed to launch."
  fi
  launch_output="${launch_output//$'\r'/}"

  status="$(sed -n 's/^Status:[[:space:]]*//p' <<<"$launch_output" | tail -1)"
  activity="$(sed -n 's/^Activity:[[:space:]]*//p' <<<"$launch_output" | tail -1)"
  total_ms="$(sed -n 's/^TotalTime:[[:space:]]*\([0-9][0-9]*\)[[:space:]]*$/\1/p' <<<"$launch_output" | tail -1)"
  [[ "$status" == "ok" ]] ||
    fail "Android cold-start run $run did not report a successful launch."
  [[ "$activity" == "$component_name" || "$activity" == "$expanded_component_name" ]] ||
    fail "Android cold-start run $run opened an unexpected activity."
  [[ "$total_ms" =~ ^[1-9][0-9]*$ ]] ||
    fail "Android cold-start run $run returned an invalid TotalTime."

  times[${#times[@]}]="$total_ms"
  echo "run_${run}_total_ms=$total_ms"
done

sorted_times="$(printf '%s\n' "${times[@]}" | LC_ALL=C sort -n)"
median_position=$((10#$run_count / 2 + 1))
median_ms="$(sed -n "${median_position}p" <<<"$sorted_times")"
worst_ms="$(tail -1 <<<"$sorted_times")"
median_target_met=false
if ((10#$median_ms <= 10#$target_ms)); then
  median_target_met=true
fi

echo "median_total_ms=$median_ms"
echo "worst_total_ms=$worst_ms"
echo "target_median_ms=$target_ms"
echo "median_target_met=$median_target_met"
