# 08. 스토어 제출 준비 기록

> 상태: 초안. `store/metadata.json`의 `ready_for_submission`이 `false`인 동안 Play Console/App Store Connect에 그대로 제출하지 않는다.
>
> 이 문서는 제출용 운영 기록이며 [요구사항](01-requirements.md), [개발 및 검증](03-development-and-validation.md), [릴리스 자동화](04-release-automation.md), [구현 계획](05-implementation-plan.md), [리스크 및 결정](06-risks-and-decisions.md)을 변경하지 않는다.

## 1. 관리 대상

- `store/metadata.json`: 한국어 Play/App Store 문구, 공개 URL, privacy 답변 초안
- `scripts/test-store-metadata.rb`: 필드 길이, 앱 식별자, 기능 범위, 공개 페이지와 앱 내 고지의 일치 검사
- `scripts/check-android-release-privacy.sh`: release merged manifest의 package, permission, network security config, cleartext traffic allowlist 검사
- `scripts/check-android-artifact-size.sh`: Android release AAB 기준선과 허용 증가량의 단일 진입점
- `scripts/check-ios-app-privacy.sh`: built app의 usage-description key와 embedded privacy manifest 검사
- `scripts/generate-app-icons.swift`, `scripts/test-app-icon-assets.rb`: 플랫폼 및 App Store/Google Play listing 앱 아이콘 결정적 생성과 크기/alpha/catalog/용량 계약 검사
- `scripts/generate-store-graphics.swift`, `scripts/test-store-graphics.rb`: Google Play feature graphic 결정적 생성과 크기/color/safe-area 계약 검사
- `app/integration_test/store_screenshot_test.dart`, `app/test_driver/store_screenshot_driver.dart`: 합성 fixture 화면 재현과 실제 device PNG 회수
- `scripts/setup-android-store-emulator.sh`, `scripts/capture-android-store-screenshots.sh`, `scripts/capture-ios-store-screenshots.sh`, `scripts/normalize-store-screenshots.swift`, `scripts/test-store-screenshots.rb`: 고정 Android AVD 준비, 두 플랫폼 캡처, opaque RGB 정규화와 manifest/해상도/alpha 계약 검사
- `store/screenshots/`: platform별 screenshot 후보, 한국어 alt text와 fail-closed 승인 상태
- `docs/index.html`: GitHub Pages용 제품/정책 진입점
- `docs/privacy-policy.html`: 한국어·영어 공개 개인정보처리방침
- `docs/support.html`: 한국어·영어 공개 지원 및 개인정보 문의 경로
- `app/lib/features/about/presentation/privacy_and_support_page.dart`: 네트워크 연결 없이 앱 안에서 확인하는 개인정보/지원 고지

현재 앱 UI가 한국어로만 구현돼 있으므로 첫 제출 locale은 `ko-KR` 하나다. 영어 개인정보처리방침은 정책 접근성을 위해 제공하지만, en-US store listing은 앱 UI를 영어로 현지화하고 검증한 뒤에만 추가한다.

## 2. 공식 필드 계약

2026-07-17에 확인한 제출 한도다. Store Console에 입력하기 직전에 공식 문서를 다시 확인한다.

| Store | 필드 | 현재 한도 | 공식 근거 |
| --- | --- | ---: | --- |
| Google Play | 앱 이름 | 30자 | [Play 앱 설정](https://support.google.com/googleplay/android-developer/answer/9859152?hl=ko) |
| Google Play | 간단한 설명 | 80자 | [Play 앱 설정](https://support.google.com/googleplay/android-developer/answer/9859152?hl=ko) |
| Google Play | 자세한 설명 | 4,000자 | [Play 앱 설정](https://support.google.com/googleplay/android-developer/answer/9859152?hl=ko) |
| App Store | 이름 | 2~30자 | [App information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/) |
| App Store | 부제 | 30자 | [App information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/) |
| App Store | 프로모션 문구 | 170자 | [Platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information) |
| App Store | 설명 | 4,000자 | [Platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information) |
| App Store | 키워드 | UTF-8 100 bytes | [Platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information) |

자동 검사는 문자 수와 byte 수를 구분한다. Store 정책은 단순 길이 외에도 오해를 부르는 문구, 과도한 keyword, 순위·가격 표현을 금지하므로 [Google Play metadata 정책](https://support.google.com/googleplay/android-developer/answer/9898842?hl=ko)과 실제 화면을 사람이 함께 검토한다.

## 3. 공개 URL

예정 URL:

- 개인정보처리방침: `https://dldnfl1357.github.io/markspeak/privacy-policy.html`
- 지원: `https://dldnfl1357.github.io/markspeak/support.html`

GitHub Pages를 `main` 브랜치의 `/docs`에서 게시한 다음 아래 조건을 모두 확인해야 한다.

1. 로그아웃한 브라우저와 모바일 네트워크에서 인증 없이 HTTP 200으로 열린다.
2. 지역 제한, PDF, 수정 가능한 form이 아닌 정적 HTML이다.
3. 개인정보처리방침에서 앱 이름/패키지, 접근 정보, 수집·공유, 보관·삭제, 문의 경로를 확인할 수 있다.
4. 지원 페이지의 공개 이슈 링크가 열리고 민감정보를 게시하지 말라는 경고가 보인다.
5. Play Console의 developer entity가 확정되면 정책의 앱/운영 주체 표기가 listing과 맞는지 다시 확인한다.

Google Play는 모든 앱에 공개 개인정보처리방침과 앱 안의 링크 또는 본문을 요구한다. 정책에는 접근·수집·사용·공유, 보안 처리, 보관·삭제, 문의 경로를 사실대로 적어야 한다. [Google Play 개인정보처리방침 정책](https://support.google.com/googleplay/android-developer/answer/17190352?hl=ko)을 제출 시 다시 읽는다. Apple도 iOS 앱에 privacy policy URL을 요구한다. [App Store Connect 앱 개인정보 관리](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)를 기준으로 입력한다.

## 4. Privacy/Data safety 답변 초안

현재 소스와 dependency lockfile 기준 초안:

| 질문 | 초안 | 근거/주의 |
| --- | --- | --- |
| 개발자 또는 통합 SDK가 데이터를 수집하는가 | 아니요 | 서버, analytics, ads, crash reporting, account 없음 |
| 개발자가 데이터를 제3자와 공유하는가 | 아니요 | 앱이 developer endpoint로 전송하지 않음 |
| tracking을 하는가 | 아니요 | advertising ID/tracking SDK 없음 |
| 계정 생성이 있는가 | 아니요 | 인증과 계정 저장 없음 |
| 사용자가 선택한 문서를 앱이 접근하는가 | 예, 명시 선택 시 | app-owned storage에 복사하고 외부 원본은 보존 |
| 삭제 경로가 있는가 | 예 | 앱 목록 삭제로 내부 복사본, metadata, progress 삭제 |
| TTS가 문장을 처리하는가 | 예, OS service | 기기에 설정된 TTS engine에 전달; engine/voice download 정책 별도 |
| OS backup/file provider가 관여할 수 있는가 | 예 | 사용자 플랫폼 설정과 provider 정책 별도 |

이 표는 Console 정답을 대신하지 않는다. Google은 배포 중인 모든 artifact와 third-party SDK를 포함해 답변하라고 요구한다. [Data safety 안내](https://support.google.com/googleplay/android-developer/answer/10787469?hl=ko)에 따라 release마다 다음을 다시 조사한다.

- `app/pubspec.lock`, Android manifest merge 결과, iOS privacy manifest와 embedded framework
- 새 권한, URL scheme, network endpoint, analytics/crash/ads SDK 유무
- OS TTS와 file provider가 현재 Store 정의에서 system service로 처리되는지
- 오래된 active artifact가 현재 답변과 다른 데이터 처리를 하는지

현재 생성 artifact의 자동 근거:

- Android release merged manifest는 `com.woori.markspeak.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`만 허용하고 `INTERNET`, `AD_ID`, 저장소/위치 권한과 cleartext traffic 추가 시 실패한다.
- iOS app bundle에 포함된 Flutter, file selector, shared preferences, SQLite privacy manifest는 tracking=false, collected data 없음, tracking domain 없음이어야 한다.
- Simulator Debug의 Flutter tool 연결용 `NSLocalNetworkUsageDescription`은 정확한 SDK 문구일 때만 별도 허용한다. 실제 beta archive에는 이 예외를 허용하지 않는다.

App Store Connect의 현재 초안은 “No, we do not collect data from this app”이다. 이는 Apple이 요구하는 developer와 third-party partner 전체 범위의 binary 검토 뒤에만 게시한다.

## 5. 문구의 제품 범위

`store/metadata.json`은 다음을 반드시 포함한다.

- Markdown 파일을 사용자가 직접 선택한다.
- 앱 전용 복사본을 만들고 외부 원본은 수정/삭제하지 않는다.
- 계정, 광고, 분석 SDK, developer server, cloud TTS가 없다.
- 재생 위치는 기기에 저장한다.
- 앱이 비활성화되거나 background로 이동하면 일시정지하며, background/lock-screen 연속 재생은 보장하지 않는다.
- document sync와 source 자동 갱신은 제공하지 않는다.

`scripts/test-store-metadata.rb`는 식별자와 필드 길이뿐 아니라 외부 원본 보존 및 foreground-only 문구가 빠지면 실패한다.

## 6. Screenshot, 아이콘과 feature graphic 계획

실제 release candidate에서 합성 fixture만 사용해 캡처한다. 개인 문서, 실명 파일명, 전체 경로, 알림의 개인 정보가 이미지에 들어가면 안 된다.

| 순서 | 화면 | 보여 줄 가치 | 상태 |
| ---: | --- | --- | --- |
| 1 | 빈 문서 목록 | 시스템 파일 선택기로 시작 | iOS 후보 · Android 후보 |
| 2 | 합성 문서 목록 | 최근 문서와 이어 듣기 | iOS 후보 · Android 후보 |
| 3 | Markdown reader | 제목/목록 표시와 player bar | iOS 후보 · Android 후보 |
| 4 | 음성/코드 설정 | 기기 음성, 속도, 코드 정책 | iOS 후보 · Android 후보 |
| 5 | 개인정보 및 지원 | local-only 경계와 삭제 의미 | iOS 후보 · Android 후보 |

`store_screenshot_test.dart`는 production 앱에 demo mode를 추가하지 않고 provider override로 fake repository, fake TTS와 고정된 한국어 Markdown만 주입한다. host driver가 실제 Simulator/device에서 위 다섯 PNG를 회수하고, Swift 정규화기가 alpha 없는 sRGB RGB로 평탄화한다. `store/screenshots/manifest.json`이 파일 순서, platform, 한국어 alt text와 `pending`/`candidate`/`approved` 상태를 관리한다. 모든 platform 파일이 사람 검토까지 끝나기 전에는 `ready_for_submission: false`를 유지한다.

현재 iOS 후보 5장은 iPhone 17 Pro Max Simulator에서 `1320x2868`, Android 후보 5장은 Android 15/API 35 Google APIs arm64 Pixel 2 Emulator에서 `1080x1920` portrait로 캡처했다. 두 세트 모두 opaque sRGB RGB 크기·hash 계약과 원본 해상도 육안 검수를 통과했다. Android 세트는 같은 AVD에서 두 번 캡처해 정규화 후 SHA-256이 동일함도 확인했다. debug fixture 후보이므로 실제 release candidate로 재캡처하기 전에는 `candidate`이며 한 플랫폼 이미지를 다른 store 제출물로 재사용하지 않는다.

Apple은 iPhone 6.9-inch portrait에 `1260x2736`, `1290x2796`, `1320x2868`을 허용하고 screenshot alpha를 금지한다. Google Play는 최소 2장을 요구하며 app 추천 노출을 위해 최소 1080px의 9:16 portrait screenshot 4장 이상을 권장하고, opaque PNG/JPEG와 실제 앱 경험을 요구한다. 기준은 [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)과 [Google Play preview assets](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en)이다.

앱 아이콘은 기본 Flutter 자산을 문서와 음성 파동을 결합한 MarkSpeak 자산으로 교체했다. 불투명 RGB 1024px App Store/iOS 원본, 32-bit RGBA 512px Google Play listing 원본, iOS 전체 크기, Android legacy·round raster, API 26 adaptive foreground/background와 API 33 monochrome layer를 제공한다. 모든 raster는 `scripts/generate-app-icons.swift` 한 소스에서 생성하고 `scripts/test-app-icon-assets.rb`가 크기, color type, alpha, Play 1024KB 상한, catalog와 manifest 연결을 검사한다.

Android 공식 지침에 맞춰 adaptive layer는 108dp이고 주요 도형은 중앙 66dp 안전 영역 안에 둔다. Apple용 원본은 1024×1024 정사각형 RGB이며 시스템 mask를 미리 그리지 않는다. Google Play 원본은 512×512 sRGB RGBA이고 모든 픽셀을 불투명한 full-square 배경으로 채운다. Play가 corner radius와 shadow를 동적으로 적용하므로 원본에는 둘 다 넣지 않는다. 기준은 [Android adaptive icon](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive), [Apple app icon](https://developer.apple.com/design/human-interface-guidelines/app-icons/), [Google Play preview assets](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en)과 [Google Play icon design](https://developer.android.com/distribute/google-play/resources/icon-design-specifications) 공식 문서다.

Google Play listing에 필수인 feature graphic은 `google-play-feature-graphic-1024x500.png`으로 관리한다. 앱 아이콘을 그대로 확대하지 않고 문서 목록이 음성으로 이어지는 가로 구성을 사용하며, 번역이 필요한 글자·순위·가격·store badge·기기 frame은 넣지 않는다. 생성기는 full-bleed 1024×500 sRGB RGB PNG를 만들고 핵심 page/text/wave 색상이 중앙 safe area 밖으로 나가면 테스트를 실패시킨다. 현재 파일은 자동 계약과 원본 해상도 육안 검토를 통과한 후보이며 Play Console에서 앱 아이콘과 함께 보이는 실제 crop을 확인하기 전에는 최종 승인하지 않는다. [Google Play preview assets](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en)은 feature graphic에 1024×500 JPEG 또는 24-bit PNG(no alpha)를 요구한다.

## 7. Artifact 크기 회귀

이전 승인 상태에서 일회용 JKS로 만든 Android release AAB 비교 기준선은 `52,133,909 bytes`다. CI와 beta workflow는 `scripts/check-android-artifact-size.sh`로 실제 release AAB 크기를 기록하고 기준선보다 `5,242,880 bytes`를 초과해 증가하면 실패한다. 범용 측정 로직은 `scripts/check-artifact-size.sh`에 두되 Android wrapper가 두 숫자의 단일 소스다.

이 값은 Play delivery download size가 아니라 저장소의 회귀 감지 기준이다. Flutter/engine/plugin을 의도적으로 바꿔 예산을 넘기면 PR에서 원인을 기록하고 새 release artifact를 검증한 뒤 기준선을 갱신한다. 크기를 맞추기 위해 서명, symbol 또는 필수 기능을 임의로 제거하지 않는다.

최종 아이콘 적용 뒤 로컬 일회용 JKS release AAB는 `52,182,168 bytes`였다. 아이콘 적용 직전 검증값 `52,160,480 bytes`보다 `21,688 bytes`, 비교 기준선보다 `48,259 bytes` 증가했으며 현재 예산 안이다.

## 8. 제출 전 체크리스트

- [x] 앱 안에서 개인정보/지원 본문 접근 가능
- [x] 공개 개인정보/지원 정적 HTML 작성
- [x] ko-KR store 문구와 필드 길이 자동 검사
- [x] background/lock-screen 미보장 문구 포함
- [x] release AAB 크기 기준선과 급증 차단 구현
- [x] iOS/App Store, Google Play listing 및 Android legacy·round·adaptive·monochrome 앱 아이콘 적용
- [x] Google Play 1024×500 opaque feature graphic 후보와 자동 계약 준비
- [x] 합성 fixture screenshot 재현·캡처·manifest 계약과 iOS 6.9-inch 후보 5장 준비
- [ ] GitHub Pages 게시 및 두 URL 외부 HTTP 200 확인
- [ ] Store developer entity와 privacy contact 최종 확정
- [ ] 실제 RC screenshot 준비
- [ ] release binary/SDK/permission 기준 privacy 답변 재검토
- [ ] 실제 기기 TTS, 접근성, 오프라인, 30분 재생 QA
- [ ] Internal/TestFlight 설치본의 store 문구 일치 확인

로컬 계약 검사:

```bash
ruby scripts/test-store-metadata.rb
bash scripts/test-artifact-size.sh
bash scripts/test-android-release-privacy.sh
ruby scripts/test-app-icon-assets.rb
ruby scripts/test-store-graphics.rb
ruby scripts/test-store-screenshots.rb
# macOS only
swiftc -typecheck scripts/generate-app-icons.swift
swiftc -typecheck scripts/generate-store-graphics.swift
swiftc -typecheck scripts/normalize-store-screenshots.swift
bash scripts/test-ios-app-privacy.sh
```
