# Store screenshot 후보

이 디렉터리는 실제 MarkSpeak UI를 합성 Markdown fixture와 fake TTS로 재현해 캡처한 제출 후보를 보관한다. 개인 문서, 실명 파일명, 전체 경로, 계정 자격 증명과 알림 정보는 사용하지 않는다. screenshot test는 provider 경계만 교체하며 production 앱에 demo mode나 fixture 코드를 추가하지 않는다.

## 현재 상태

- `ios-6.9/`: iPhone 17 Pro Max Simulator에서 만든 6.9-inch portrait 후보 5장
- `android-phone/`: Android 15 Pixel 2 arm64 Emulator에서 만든 1080x1920 portrait 후보 5장
- `manifest.json`: 순서, 파일, 한국어 alt text, 검수한 파일의 SHA-256과 `pending`/`candidate`/`approved` 상태의 단일 소스

`candidate`는 합성 fixture와 자동 계약을 통과했다는 뜻이지 실제 release candidate 승인이라는 뜻은 아니다. 재캡처하면 SHA-256 계약이 의도적으로 실패하므로 새 이미지를 육안 검수하고 manifest hash를 갱신해야 한다. 실제 store binary로 다시 캡처하고 사람 검토를 마친 뒤에만 `approved`와 `ready_for_submission: true`로 바꾼다.

## iOS 캡처

macOS에서 Flutter 3.44.6과 iPhone 17 Pro Max Simulator를 준비한 뒤 저장소 루트에서 실행한다.

```bash
FLUTTER_BIN=/absolute/path/to/flutter scripts/capture-ios-store-screenshots.sh
```

스크립트는 상태 표시줄을 고정하고 실제 앱 화면 다섯 개를 캡처한 뒤, PNG를 alpha 없는 sRGB RGB로 정규화하고 계약 검사를 실행한다. 기본 출력은 Apple 6.9-inch 규격 중 `1320x2868`이며 사용 가능한 simulator runtime에 따라 공식 허용 크기 `1260x2736` 또는 `1290x2796`도 받아들인다.

## Android 캡처

macOS에서 Android command-line tools를 준비한 뒤 고정된 Android 15/API 35 Google APIs arm64 Pixel 2 AVD를 한 번 설정한다. setup 스크립트는 같은 이름의 기존 AVD를 강제로 덮어쓰지 않는다.

```bash
MARKSPEAK_ANDROID_SDK_ROOT=/absolute/path/to/android-sdk \
  scripts/setup-android-store-emulator.sh
FLUTTER_BIN=/absolute/path/to/flutter \
MARKSPEAK_ANDROID_SDK_ROOT=/absolute/path/to/android-sdk \
  scripts/capture-android-store-screenshots.sh
```

capture 스크립트는 전용 AVD만 사용하고 1080x1920, 420dpi, light mode, 기본 글자 크기, 애니메이션 해제와 Asia/Seoul timezone을 확인한다. 같은 integration test와 driver로 다섯 장을 회수한 뒤 alpha 없는 sRGB RGB로 정규화하고 manifest 계약을 실행한다. Google Play 후보는 24-bit PNG, alpha 없음, 1080x1920 portrait로 고정한다. 첫 세 장은 UI 핵심 흐름을 우선하고 별도 홍보 문구나 device frame을 덧붙이지 않는다. 각 alt text는 `manifest.json`에서 관리한다.

공식 기준:

- [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)
- [Google Play preview asset requirements](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en)
