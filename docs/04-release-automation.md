# 04. Play Store / App Store 배포 자동화

## 1. 배포 원칙

완전 자동화의 대상은 빌드와 테스트 배포다. 실제 프로덕션 공개는 GitHub Environment 승인 뒤 승격한다.

```mermaid
flowchart TD
    PR["Pull request"] --> CI["format / analyze / test / build"]
    TAG["vX.Y.Z tag"] --> GATE["CI 재검증"]
    GATE --> AND["AAB → Play Internal"]
    GATE --> IOS["IPA → TestFlight"]
    AND --> QA["실제 기기 QA"]
    IOS --> QA
    QA --> APPROVE["Production 승인"]
    APPROVE --> GP["Play 단계적 출시"]
    APPROVE --> AS["App Store 제출/출시"]
```

태그만으로 프로덕션에 즉시 공개하지 않는다. 잘못된 서명, 스토어 메타데이터, 심사 질문, 규정 변경은 CI만으로 안전하게 판단할 수 없다.

## 2. 자동화 범위

| 이벤트 | Android | iOS |
| --- | --- | --- |
| Pull request | analyze/test/debug AAB | analyze/test, 필요 시 unsigned simulator build |
| `main` push | release build smoke, artifact 보관 | 선택적으로 simulator build |
| `vX.Y.Z` tag | signed AAB → Internal track | signed IPA → TestFlight |
| 수동 `workflow_dispatch` + 승인 | Internal → Production 단계적 승격 | 빌드 선택 → 제출 또는 수동 release |

## 3. 최초 1회 수동 준비

CI가 앱 자체와 계약을 만들 수는 없다. 아래는 계정 소유자가 직접 완료한다.

### 3.1 공통

- 실제 Android applicationId와 iOS Bundle ID 확정
- 앱 이름, 아이콘, 스크린샷, 설명, 지원 URL, 개인정보처리방침 URL 준비
- 연령 등급, 콘텐츠 권리, 암호화/수출 규정, 개인정보 설문 응답
- 유료 계약/세금/은행 계약이 필요한 계정이면 계약 상태 확인
- `main` branch protection과 GitHub `production` Environment 승인자 설정

### 3.2 Google Play

1. Play Console 개발자 계정과 앱 record를 만든다.
2. upload key를 생성한다.
3. Play App Signing을 설정한다. 신규 Google Play 앱은 App Bundle과 Play App Signing 흐름을 기준으로 한다.
4. 첫 AAB를 Internal track에 업로드해 package name과 서명을 고정한다.
5. Google Cloud project에서 Google Play Developer API를 활성화한다.
6. 전용 service account를 만들고 Play Console 사용자로 초대한다.
7. CI에 필요한 최소 앱 권한만 부여한다. 결제/재무 권한은 이 앱에 필요하지 않다.

Google 공식 문서는 service account를 서버 간 자동화의 일반적인 방식으로 안내하며, Cloud project/API 활성화와 Play Console 권한 부여를 모두 요구한다.

### 3.3 Apple

1. Apple Developer Program과 App Store Connect에서 App ID/app record를 만든다.
2. Xcode에서 Team, Bundle ID, signing capability를 설정하고 실제 기기 build를 성공시킨다.
3. App Store Connect API team key를 만들고 `.p8`, Key ID, Issuer ID를 안전하게 보관한다. `.p8`은 다시 내려받을 수 없으므로 원본을 별도 보관한다.
4. 배포 인증서와 provisioning profile을 준비한다.
5. fastlane `match`를 쓸 private signing repository와 암호를 준비한다.
6. 로컬에서 한 번 archive와 TestFlight upload를 성공시킨다.

중요: App Store Connect API key는 업로드 인증에 쓰이지만 IPA 코드 서명을 대신하지 않는다. 배포 인증서와 provisioning profile이 별도로 필요하다.

## 4. 버전 규칙

- 사용자 버전: SemVer `MAJOR.MINOR.PATCH`
- Git tag: `vMAJOR.MINOR.PATCH`
- Flutter build name: tag의 숫자 부분
- build number: GitHub `run_number` 또는 별도 단조 증가 counter

예:

```text
Git tag        v1.3.0
build name     1.3.0
build number   248
Android        versionName=1.3.0, versionCode=248
iOS            CFBundleShortVersionString=1.3.0, CFBundleVersion=248
```

같은 store app에서 build number는 되돌아가면 안 된다. CI 이전이나 repository 변경으로 `run_number`가 초기화될 가능성이 있으면 Play/App Store의 최신 build number를 조회해 `+1`하는 release script를 추가한다.

## 5. 저장소 파일

```text
Gemfile
fastlane/
├── Appfile
└── Fastfile
.github/workflows/
├── ci.yml
├── release-beta.yml
└── promote-production.yml
```

`Gemfile.lock`을 커밋해 fastlane과 모든 전이 gem 버전/checksum을 고정한다. 현재 release 도구 기준은 fastlane 2.237.0, Ruby 3.3.12, Bundler 4.0.16이다. `ruby/setup-ruby`도 release tag가 아니라 검증한 commit SHA로 고정한다. store metadata 디렉터리는 실제 자산을 관리하기 시작할 때 만든다.

```ruby
source "https://rubygems.org"

gem "fastlane", "2.237.0"
```

## 6. GitHub Secrets와 Variables

### 6.1 Secrets

| 이름 | 플랫폼 | 내용 |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Android | upload keystore의 base64 |
| `ANDROID_KEYSTORE_PASSWORD` | Android | keystore password |
| `ANDROID_KEY_ALIAS` | Android | upload key alias |
| `ANDROID_KEY_PASSWORD` | Android | key password |
| `PLAY_SERVICE_ACCOUNT_JSON` | Android | 전용 service account JSON 전체 |
| `APP_STORE_CONNECT_KEY_ID` | iOS | API Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | iOS | Issuer ID |
| `APP_STORE_CONNECT_KEY_BASE64` | iOS | `.p8` 파일 base64 |
| `MATCH_PASSWORD` | iOS | signing repo 암호화 비밀번호 |
| `MATCH_GIT_BASIC_AUTHORIZATION` | iOS | private signing repo readonly clone 인증 |

### 6.2 Variables

| 이름 | 예시 |
| --- | --- |
| `APPLE_TEAM_ID` | Apple Developer Team ID |
| `MATCH_GIT_URL` | private signing repository URL |

package name과 bundle ID는 workflow와 fastlane 양쪽에서 `com.woori.markspeak`로 검증한다. 다른 앱으로 잘못 업로드되는 것을 막기 위해 CI variable로 재정의하지 않는다.

비밀값은 PR from fork에 전달하지 않는다. secret을 파일로 복원하는 step에는 `set -x`를 켜지 않고, 임시 파일은 job 종료 시 폐기되는 runner 경로에만 만든다.

장기적으로 cloud provider와 GitHub OIDC를 사용할 수 있는 자격 증명은 static key보다 OIDC를 우선하지만, Google Play와 Apple Store 업로드 자격 증명 방식은 해당 서비스가 지원하는 범위 안에서 구성한다.

## 7. Android signing

`app/android/key.properties`는 Git에 넣지 않는다. 로컬에서는 `key.properties.example`을 복사해 실제 값으로 바꿀 수 있다. 태그 배포 CI는 비밀값을 파일에 다시 쓰지 않고 아래 환경변수를 Gradle에 직접 전달한다.

| 환경변수 | Gradle 속성 |
| --- | --- |
| `ANDROID_KEYSTORE_PATH` | `storeFile` |
| `ANDROID_KEYSTORE_PASSWORD` | `storePassword` |
| `ANDROID_KEY_ALIAS` | `keyAlias` |
| `ANDROID_KEY_PASSWORD` | `keyPassword` |

```bash
mkdir -p app/android/keystore
printf '%s' "$ANDROID_KEYSTORE_BASE64" | base64 --decode \
  > app/android/keystore/upload.jks
export ANDROID_KEYSTORE_PATH="keystore/upload.jks"
```

`key.properties` 개념 예시:

```properties
storeFile=keystore/upload.jks
storePassword=replace-with-keystore-password
keyAlias=replace-with-upload-key-alias
keyPassword=replace-with-key-password
```

`key.properties`와 환경변수는 필드별로 환경변수를 우선한다. 값이 비어 있거나 `storeFile`이 실제 파일이 아니면 release task를 즉시 실패시킨다. Debug build는 서명 재료 없이 계속 빌드할 수 있지만 release build는 절대 debug key로 폴백하지 않는다. 이 계약은 `scripts/check-android-release-signing.sh`가 fresh checkout에도 존재하는 Flutter release 진입점으로 검증하며, `scripts/test-android-release-signing-check.sh`가 예상한 서명 오류만 성공으로 인정하는지 확인한다.

Play에는 upload key만 CI에 제공한다. Play App Signing의 app signing key를 CI로 내보내지 않는다.

## 8. Fastfile 구현

현재 구현은 `fastlane/Fastfile`이다. 사용 통계를 끄고 `bundle exec` 실행을 강제하며, 필수 환경값·artifact 확장자와 크기·고정 package/bundle ID·service account JSON 형태·버전 코드와 rollout 범위를 store 호출 전에 검증한다. 아래는 핵심 동작을 요약한 코드이며 공통 fail-closed helper는 실제 파일을 기준으로 한다.

```ruby
default_platform(:android)

platform :android do
  desc "Upload signed AAB to Google Play Internal"
  lane :internal do
    upload_to_play_store(
      package_name: ENV.fetch("ANDROID_PACKAGE_NAME"),
      aab: ENV.fetch("ANDROID_AAB_PATH"),
      json_key_data: ENV.fetch("PLAY_SERVICE_ACCOUNT_JSON"),
      track: "internal",
      release_status: "completed",
      skip_upload_metadata: true,
      skip_upload_changelogs: true,
      skip_upload_images: true,
      skip_upload_screenshots: true
    )
  end

  desc "Promote tested Internal release to Production"
  lane :promote do
    upload_to_play_store(
      package_name: ENV.fetch("ANDROID_PACKAGE_NAME"),
      json_key_data: ENV.fetch("PLAY_SERVICE_ACCOUNT_JSON"),
      track: "internal",
      track_promote_to: "production",
      track_promote_release_status: ENV.fetch("PLAY_ROLLOUT").to_f == 1.0 ? "completed" : "inProgress",
      version_code: ENV.fetch("ANDROID_VERSION_CODE").to_i,
      rollout: ENV.fetch("PLAY_ROLLOUT").to_f,
      skip_upload_apk: true,
      skip_upload_aab: true,
      skip_upload_metadata: true,
      skip_upload_changelogs: true,
      skip_upload_images: true,
      skip_upload_screenshots: true
    )
  end
end

platform :ios do
  private_lane :asc_key do
    app_store_connect_api_key(
      key_id: ENV.fetch("APP_STORE_CONNECT_KEY_ID"),
      issuer_id: ENV.fetch("APP_STORE_CONNECT_ISSUER_ID"),
      key_content: ENV.fetch("APP_STORE_CONNECT_KEY_BASE64"),
      is_key_content_base64: true
    )
  end

  desc "Install readonly signing material on CI"
  lane :prepare_signing do
    setup_ci if ENV["CI"]
    match(
      type: "appstore",
      readonly: true,
      git_url: ENV.fetch("MATCH_GIT_URL"),
      app_identifier: [ENV.fetch("IOS_BUNDLE_ID")],
      team_id: ENV.fetch("APPLE_TEAM_ID"),
      api_key: asc_key
    )
  end

  desc "Upload signed IPA to TestFlight"
  lane :beta do
    upload_to_testflight(
      api_key: asc_key,
      ipa: ENV.fetch("IOS_IPA_PATH"),
      skip_waiting_for_build_processing: false,
      distribute_external: false
    )
  end

  desc "Submit a selected TestFlight build without automatic release"
  lane :submit_for_review do
    upload_to_app_store(
      api_key: asc_key,
      app_version: ENV.fetch("IOS_APP_VERSION"),
      build_number: ENV.fetch("IOS_BUILD_NUMBER"),
      skip_binary_upload: true,
      skip_metadata: true,
      skip_screenshots: true,
      submit_for_review: true,
      automatic_release: false
    )
  end
end
```

처음 `match`로 인증서/profile을 만들 때는 보안 영향을 이해한 계정 관리자가 로컬에서 수행한다. CI는 `readonly: true`만 사용한다.

## 9. PR CI

현재 구현은 `.github/workflows/ci.yml`이다. Pull request와 `work`/`main` push에서 Flutter 3.44.6, Java 17, Ruby 3.3.12를 고정하고 다음 세 job을 병렬로 실행한다.

- Ubuntu 24.04 release configuration: lockfile fastlane parse, screenshot와 Android cold-start 측정 helper 계약, release input/fail-closed, artifact 예산, Android privacy, app icon, store feature graphic·metadata·screenshot, Markdown 문서 무결성, P0 요구사항 추적성, 민감 파일 비추적과 production log allowlist 계약 테스트
- Ubuntu 24.04: format, analyze, test coverage, signing fail-closed 검사, debug AAB, 일회용 키로 release AAB 크기와 merged manifest 권한 회귀 검사
- macOS 15: 실제 SQLite/file/preferences adapter와 fake TTS를 사용해 설정·진행 위치 재실행 복원까지 확인하는 통합 테스트와 합성 store screenshot 상태 테스트를 한 iOS app launch에서 순서대로 실행하고, unsigned debug build, app icon/feature graphic/screenshot Swift 도구 typecheck와 재생성, embedded privacy manifest를 검사한다. suite 명령은 600초로 제한하고 timeout일 때만 ephemeral Simulator를 초기화해 1회 재시도하며, 일반 테스트 실패나 두 번째 timeout은 그대로 실패시킨다. beta workflow도 같은 runner와 entrypoint를 사용한다.

workflow 권한은 `contents: read`뿐이며 checkout credential을 남기지 않는다. 같은 PR의 이전 실행은 취소한다. 외부 action은 검증한 release의 전체 commit SHA로 고정한다.

workflow 핵심 단계:

```yaml
name: ci

on:
  pull_request:
  push:
    branches: [main, work]

permissions:
  contents: read

concurrency:
  group: ci-${{ github.workflow }}-${{ github.event.pull_request.number || github.ref }}
  cancel-in-progress: true

jobs:
  test:
    runs-on: ubuntu-24.04
    defaults:
      run:
        working-directory: app
    steps:
      - uses: actions/checkout@9c091bb21b7c1c1d1991bb908d89e4e9dddfe3e0 # v7.0.0
      - uses: actions/setup-java@03ad4de0992f5dab5e18fcb136590ce7c4a0ac95 # v5.6.0
        with:
          distribution: temurin
          java-version: "17"
      - uses: subosito/flutter-action@1a449444c387b1966244ae4d4f8c696479add0b2 # v2.23.0
        with:
          channel: stable
          flutter-version: "3.44.6"
          cache: true
      - run: flutter pub get --enforce-lockfile
      - run: dart format --output=none --set-exit-if-changed .
      - run: flutter analyze
      - run: flutter test --coverage
      - run: bash ../scripts/check-android-release-signing.sh
      - run: flutter build appbundle --debug
```

실제 workflow는 위 앱 품질 단계 뒤에 `$RUNNER_TEMP`의 일회용 JKS로 release AAB를 만들고 `scripts/check-android-artifact-size.sh`를 실행한다. 공통 측정기는 `scripts/check-artifact-size.sh`이고 Android wrapper가 기준선과 허용 증가량의 단일 소스다. 이 키와 artifact는 크기 회귀 확인 전용이며 store upload에 사용하지 않고, keystore는 build step 종료 trap에서 제거한다. 생성된 Android merged manifest는 앱 전용 signature permission 외의 권한, 간접 network security config와 cleartext traffic을 거부한다. macOS job은 Debug 도구의 정확한 local-network 문구만 별도 허용하고 embedded privacy manifest의 tracking, collected data, tracking domain이 모두 비어 있는지 확인한다. beta archive는 Debug 예외 없이 다시 검사한다. release configuration job은 `store/metadata.json` 필드 길이와 개인정보/지원 페이지 및 앱 내 고지의 일치, screenshot manifest의 합성 fixture 정책·alt text·해상도·alpha·fail-closed 준비 상태를 함께 검사한다.

위 SHA는 주석의 release tag를 검증한 시점의 값이다. Dependabot이나 정기 점검으로 새 release를 검토하되 tag 문자열만으로 바꾸지 않는다.

## 10. 태그 기반 beta 배포

현재 구현은 `.github/workflows/release-beta.yml`이다. tag가 `main`에 포함된 commit을 가리키는지 확인하고, strict stable SemVer와 store build-number 범위를 `scripts/release-contract.sh`로 재검증한다. 두 store job은 quality job이 모두 통과한 뒤에만 secret에 접근한다. Android signing secret은 build 단계에, Play service account JSON은 검증을 마친 artifact의 upload 단계에만 노출한다. Android upload 직전에는 동일한 release artifact 크기 예산을 다시 적용한다. 실제 upload key와 store 계정이 아직 연결되지 않았으므로 원격 업로드 성공은 미검증 상태다.

trigger:

```yaml
on:
  push:
    tags:
      - "v*.*.*"
```

trigger glob은 넓게 받고 `^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$` 계약으로 다시 거부한다. prerelease/build metadata와 leading zero는 beta 자동 배포에서 허용하지 않는다.

공통 사전 단계:

1. tag 형식을 정규식으로 재검증한다.
2. `VERSION=${GITHUB_REF_NAME#v}`로 build name을 얻는다.
3. `BUILD_NUMBER=$GITHUB_RUN_NUMBER`를 사용한다.
4. format/analyze/test를 다시 실행한다.
5. dependency cache를 사용하되 생성된 artifact는 재사용 전에 checksum/commit을 확인한다.

Android job 핵심:

```bash
cd app
flutter build appbundle --release \
  --build-name "$VERSION" \
  --build-number "$BUILD_NUMBER"

export ANDROID_AAB_PATH="$PWD/build/app/outputs/bundle/release/app-release.aab"
cd ..
bundle exec fastlane android internal
```

iOS job은 `macos-15`에서 실행한다. `app/ios/Runner.xcodeproj`의 Release/Profile은 `match AppStore com.woori.markspeak` profile과 `APPLE_TEAM_ID`를 요구하고, `ExportOptions.plist`는 manual `app-store-connect` export를 사용한다.

```bash
bundle exec fastlane ios prepare_signing

cd app
flutter build ipa --release \
  --build-name "$VERSION" \
  --build-number "$BUILD_NUMBER" \
  --export-options-plist ios/ExportOptions.plist

export IOS_IPA_PATH="$(find "$PWD/build/ios/ipa" -maxdepth 1 -name '*.ipa' -print -quit)"
test -n "$IOS_IPA_PATH"
cd ..
bundle exec fastlane ios beta
```

Apple build는 macOS runner, Xcode, signing certificate, provisioning profile이 모두 맞아야 한다. `macos-latest` 변경으로 Xcode가 바뀌면 예고 없이 깨질 수 있으므로 release 안정화 기간에는 검증된 runner image/Xcode를 명시적으로 고정한다.

## 11. 프로덕션 승격

`promote-production.yml`은 `workflow_dispatch`로만 실행하고 `environment: production`을 지정한다.

현재 구현은 workflow 시작 시 `actions: read` 권한으로 GitHub API의 `production` environment에 required reviewer rule이 실제로 있는지 확인한다. 단순히 같은 이름의 무보호 environment가 자동 생성된 경우에는 store job 전에 실패한다. Android와 iOS store job도 각각 `environment: production`을 참조하므로 승인 전에는 store secret을 사용하는 단계가 시작되지 않는다. `deployments: write` 외의 쓰기 권한은 부여하지 않는다.

승격 job은 과거 tag 안의 자동화 코드를 실행하지 않는다. workflow를 시작한 commit이 `main`에 포함됐는지 먼저 검증하고 그 정확한 commit의 잠긴 Fastfile을 사용하되, store API에는 입력으로 확인한 tag의 Android/iOS build 번호만 지정한다.

입력 예:

- stable release tag
- 정확히 테스트한 Android version code와 iOS build number
- Android rollout 비율: 0.1, 0.25, 0.5, 1.0 중 하나
- 실제 기기 QA/privacy 확인 checkbox
- `PROMOTE vX.Y.Z` 명시 확인 문자열

승인 전 확인:

- Internal/TestFlight 실제 기기 QA 완료
- crash/중대 결함 없음
- store privacy/Data safety 응답 최신
- 스크린샷/설명과 실제 기능 일치
- 새 권한이나 SDK가 정책 문서에 반영됨
- 지원 URL과 개인정보처리방침 접근 가능

Android는 지정한 Internal version code 하나만 Production으로 승격한다. 10% 단계적 출시 후 지표를 확인하고 25% → 50% → 100%로 늘린다. iOS는 이미 처리된 TestFlight build를 심사에 제출하지만 `automatic_release: false`를 강제해 심사 통과 후 공개는 다시 사람의 store 결정을 요구한다.

## 12. 롤백과 장애 대응

모바일 스토어는 이미 배포된 binary를 서버처럼 즉시 되돌릴 수 없다.

- Internal/TestFlight 문제: 해당 build 배포 중지, 새 build number로 수정본 업로드
- Play staged rollout 문제: rollout 중단 후 수정 버전 제출
- App Store 문제: 판매 중지 또는 긴급 수정 제출 검토
- 서명 키 노출: 저장소 기록만 지우는 것으로 끝나지 않는다. 자격 증명 폐기/회전 후 영향 범위 조사
- API key 실패: 권한을 넓히기 전에 만료/issuer/key ID/role/clock/signing을 확인

upload artifact와 symbol 파일, source map 성격의 `split-debug-info`를 릴리스별로 보관하면 crash 분석에 도움이 된다. 보관 기간과 접근 권한을 정한다.

Android release AAB의 비교 기준선은 52,133,909 bytes다. CI와 beta는 최대 5,242,880 bytes 증가까지만 허용하고 실제 값, 기준선, 최대값과 delta를 job summary에 기록한다. 이는 Play delivery size 제한이 아니라 NFR-007의 급격한 회귀 차단선이다. Flutter/engine/plugin 변경으로 예산을 의도적으로 넘기면 원인과 전후 값을 review한 뒤 `scripts/check-android-artifact-size.sh`의 기준선을 갱신한다.

공개 개인정보처리방침·지원 페이지, ko-KR store 문구, privacy 답변 초안과 제출 전 체크리스트는 [스토어 제출 준비 기록](08-store-submission.md)에서 관리한다. `ready_for_submission: false`인 metadata나 외부 HTTP 200을 확인하지 않은 URL은 Console에 제출하지 않는다.

## 13. 자주 실패하는 지점

- iOS API key는 있는데 signing certificate/profile이 없음
- Play service account를 Cloud에서만 만들고 Play Console 권한을 주지 않음
- `applicationId`/Bundle ID가 store record와 다름
- build number가 이전 제출보다 작음
- CI에서 debug keystore로 release를 빌드함
- TestFlight upload 성공 직후 processing 완료로 오해함
- tag workflow가 PR secret을 기대함
- production에 metadata까지 자동 덮어씀
- 개인정보 설문은 자동화했지만 실제 SDK 변경을 반영하지 않음

## 14. 공식 참고 자료

- [Google Play Developer API 시작](https://developers.google.com/android-publisher/getting_started)
- [Android 앱 서명과 Play App Signing](https://developer.android.com/studio/publish/app-signing)
- [Play Console에 App Bundle 업로드](https://developer.android.com/studio/publish/upload-bundle)
- [Apple App Store Connect API key 생성](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api)
- [Apple build 업로드](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)
- [Flutter Android 릴리스](https://docs.flutter.dev/deployment/android)
- [Flutter iOS 릴리스](https://docs.flutter.dev/deployment/ios)
- [fastlane Google Play 업로드](https://docs.fastlane.tools/actions/upload_to_play_store/)
- [fastlane TestFlight 업로드](https://docs.fastlane.tools/actions/upload_to_testflight/)
- [GitHub Actions secrets](https://docs.github.com/actions/security-guides/using-secrets-in-github-actions)
- [GitHub deployment environments](https://docs.github.com/actions/deployment/targeting-different-environments/using-environments-for-deployment)
