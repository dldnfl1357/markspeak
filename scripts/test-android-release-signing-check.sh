#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
contract="$repository_root/scripts/check-android-release-signing.sh"
temporary_directory="$(mktemp -d)"
trap 'rm -rf "$temporary_directory"' EXIT

fake_bin="$temporary_directory/bin"
invocation_log="$temporary_directory/flutter-invocation"
mkdir -p "$fake_bin"

cat >"$fake_bin/flutter" <<'FAKE_FLUTTER'
#!/usr/bin/env bash

set -euo pipefail

{
  printf '%s\n' "$PWD"
  printf '%s\n' "$@"
} >"$FAKE_FLUTTER_INVOCATION_LOG"

case "${FAKE_FLUTTER_RESULT:-expected_failure}" in
  expected_failure)
    echo "Release signing is not configured: missing keyAlias, keyPassword, storeFile, storePassword." >&2
    exit 1
    ;;
  unexpected_failure)
    echo "Synthetic unrelated build failure." >&2
    exit 1
    ;;
  success)
    exit 0
    ;;
  *)
    echo "Unknown fake Flutter result." >&2
    exit 2
    ;;
esac
FAKE_FLUTTER
chmod +x "$fake_bin/flutter"

PATH="$fake_bin:$PATH" \
  FAKE_FLUTTER_INVOCATION_LOG="$invocation_log" \
  bash "$contract" >/dev/null

expected_invocation="$repository_root/app
build
appbundle
--release
--no-pub"
actual_invocation="$(cat "$invocation_log")"
if [[ "$actual_invocation" != "$expected_invocation" ]]; then
  echo "The signing check did not use the expected Flutter release entrypoint." >&2
  printf 'Expected:\n%s\nActual:\n%s\n' "$expected_invocation" "$actual_invocation" >&2
  exit 1
fi

if PATH="$fake_bin:$PATH" \
  FAKE_FLUTTER_INVOCATION_LOG="$invocation_log" \
  FAKE_FLUTTER_RESULT=unexpected_failure \
  bash "$contract" >/dev/null 2>&1; then
  echo "An unrelated Flutter failure was accepted as a signing rejection." >&2
  exit 1
fi

if PATH="$fake_bin:$PATH" \
  FAKE_FLUTTER_INVOCATION_LOG="$invocation_log" \
  FAKE_FLUTTER_RESULT=success \
  bash "$contract" >/dev/null 2>&1; then
  echo "A successful unsigned release build was accepted." >&2
  exit 1
fi

echo "Android release signing check tests passed."
