#!/usr/bin/env bash

set -euo pipefail

fail() {
  echo "$1" >&2
  exit 1
}

if [[ $# -lt 3 || $# -gt 4 ]]; then
  fail "Usage: check-artifact-size.sh <artifact> <baseline-bytes> <max-growth-bytes> [label]"
fi

artifact_path="$1"
baseline_bytes="$2"
max_growth_bytes="$3"
artifact_label="${4:-Release artifact}"

[[ -f "$artifact_path" ]] || fail "Release artifact is missing or not a regular file."
[[ -s "$artifact_path" ]] || fail "Release artifact is empty."
[[ "$baseline_bytes" =~ ^[1-9][0-9]*$ ]] || fail "Baseline bytes must be a positive decimal integer."
[[ "$max_growth_bytes" =~ ^(0|[1-9][0-9]*)$ ]] || fail "Maximum growth bytes must be a non-negative decimal integer."
[[ "$artifact_label" != *$'\n'* && "$artifact_label" != *$'\r'* ]] || fail "Artifact label must be one line."

baseline_number=$((10#$baseline_bytes))
growth_number=$((10#$max_growth_bytes))
maximum_bytes=$((baseline_number + growth_number))
(( maximum_bytes >= baseline_number )) || fail "Artifact size budget overflowed."

actual_bytes="$(wc -c <"$artifact_path" | tr -d '[:space:]')"
[[ "$actual_bytes" =~ ^[1-9][0-9]*$ ]] || fail "Could not measure the release artifact."
actual_number=$((10#$actual_bytes))
delta_bytes=$((actual_number - baseline_number))

printf '%s size: %s bytes (baseline %s, maximum %s, delta %+d).\n' \
  "$artifact_label" \
  "$actual_number" \
  "$baseline_number" \
  "$maximum_bytes" \
  "$delta_bytes"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    printf 'artifact_size_bytes=%s\n' "$actual_number"
    printf 'baseline_size_bytes=%s\n' "$baseline_number"
    printf 'maximum_size_bytes=%s\n' "$maximum_bytes"
  } >>"$GITHUB_OUTPUT"
fi

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    printf '### %s size\n\n' "$artifact_label"
    printf '| Actual | Baseline | Maximum | Delta |\n'
    printf '| ---: | ---: | ---: | ---: |\n'
    printf '| %s bytes | %s bytes | %s bytes | %+d bytes |\n' \
      "$actual_number" \
      "$baseline_number" \
      "$maximum_bytes" \
      "$delta_bytes"
  } >>"$GITHUB_STEP_SUMMARY"
fi

if (( actual_number > maximum_bytes )); then
  fail "$artifact_label exceeds its allowed growth budget."
fi
