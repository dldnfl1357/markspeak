# 03. 개발 및 검증

## 1. 개발 환경

출시 시점의 Flutter stable을 사용한다. 개인 PC와 CI가 같은 버전을 쓰도록 FVM을 선택적으로 도입하거나, `.github/workflows`의 Flutter 버전과 로컬 버전을 명시적으로 맞춘다.

필수 도구:

- Flutter stable 및 포함된 Dart SDK
- Android Studio, Android SDK, emulator
- Xcode와 CocoaPods — iOS 빌드에는 macOS 필요
- Ruby/Bundler — fastlane 버전 고정
- Git

환경 확인:

```bash
flutter doctor -v
flutter --version
ruby --version
bundle --version
```

## 2. 프로젝트 초기화

저장소 루트에서 실행한다. `app/` 디렉터리가 이미 있다면 덮어쓰지 말고 상태를 먼저 확인한다.

```bash
flutter create \
  --org com.yourdomain \
  --project-name markdown_voice \
  --platforms android,ios \
  app
```

`com.yourdomain`은 실제 소유 식별자로 바꾼다. 이어서 `app/`에서 필요한 패키지를 추가하되, AI 에이전트는 각 패키지의 현재 유지 상태와 플랫폼 지원을 확인한 뒤 최소 세트만 설치한다.

초기 품질 게이트:

```bash
cd app
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build appbundle --debug
```

CI는 추가로 iOS Simulator 통합 테스트와 build, Android release signing의 fail-closed 동작을 검증한다.

```bash
ruby ../scripts/run-ios-simulator-test.rb \
  --timeout-seconds 600 \
  <simulator-udid> \
  integration_test/ios_ci_suite_test.dart
flutter build ios --simulator --debug
cd ..
bash scripts/check-android-release-signing.sh
```

CI entrypoint는 import/relaunch와 합성 screenshot 상태 계약을 한 app launch에 등록한다. iOS Simulator의 VM service 발견은 unified log reader에 의존하므로, 테스트 파일마다 앱을 다시 띄워 debug connection 횟수를 늘리지 않는다. 전체 명령이 timeout일 때만 ephemeral Simulator를 초기화해 1회 재시도하고, 테스트 assertion 실패는 재시도하지 않는다. 개별 흐름을 진단할 때는 각 원본 integration test 파일을 직접 실행한다.

## 3. 브랜치와 변경 단위

- `main`: 출시 후보를 유지하는 언제든 빌드 가능한 상태
- `work`: 검증을 마친 개발 사이클을 통합하는 기준선. 기능 브랜치는 최신 `work`에서 만들고 검증 뒤 다시 `work`에 병합한다.
- `feature/<short-name>`: 기능 개발
- `fix/<short-name>`: 결함 수정
- `release/<version>`: 스토어 제출 안정화가 필요할 때만 사용

한 PR에는 하나의 사용자 가치 또는 하나의 인프라 변경만 담는다. 의존성 대량 업데이트와 기능 개발을 같은 PR에 섞지 않는다.

권장 커밋 예:

```text
feat(reader): compile headings and lists into speech segments
fix(playback): ignore stale completion callback after document switch
test(import): cover invalid UTF-8 and oversized files
ci(release): upload tagged Android build to internal track
```

## 4. 구현 순서

### 4.1 Vertical slice 1: 텍스트 한 문장 재생

- 빈 Flutter 앱 실행
- `SpeechEngine` 계약 작성
- `flutter_tts` adapter 작성
- fake engine 단위 테스트
- 입력된 고정 문장을 재생/정지하는 임시 화면
- Android/iOS 실제 기기에서 한국어 음성 확인

목적은 UI 완성이 아니라 TTS plugin의 실제 제약을 조기에 확인하는 것이다.

### 4.2 Vertical slice 2: 파일 하나 가져와 읽기

- 시스템 파일 선택기
- 크기와 UTF-8 검증
- 앱 내부 atomic copy
- AST 기반 compiler
- reader 화면과 재생 상태 머신
- 세그먼트 완료 시 진행 위치 저장

### 4.3 Vertical slice 3: 문서 라이브러리

- SQLite schema/migration
- 목록, 최근 정렬, 삭제
- 설정 저장과 음성 폴백
- 오류/빈 상태 UI

### 4.4 Store-ready

- 접근성, 다크 모드, 로컬라이징
- 앱 아이콘, 스플래시, 개인정보처리방침
- 실제 기기 장시간/interrupt 테스트
- CI, internal/TestFlight 자동 업로드

## 5. 테스트 전략

Flutter 공식 분류에 맞춰 unit, widget, integration 테스트를 사용한다. plugin이 끼는 지점은 unit test만으로 완료 처리하지 않는다.

| 계층 | 대상 | 실행 빈도 |
| --- | --- | --- |
| 순수 unit | Markdown compiler, chunker, 상태 머신, fallback, migration 계산, 설정·정지 실패 뒤 제어 차단/재준비, foreground 이탈 pause/no-auto-resume, reader 초기화·설정 저장 중 controller dispose 취소와 engine 정리, 문서 목록 controller의 중복 import·stale load·dispose 경합, repository startup recovery 선완료·원인 오류 보존·cleanup retry, repository provider 생성 대기 중 dispose·close 실패 재시도, repository/database close 실패 재시도와 동시 종료 병합 | 모든 PR |
| repository unit | fake filesystem/DB를 사용한 import, delete, progress | 모든 PR |
| widget | 문서 목록, reader, player control, 설정 실패 뒤 비활성화/설정 재적용 복구, Flutter lifecycle의 pause/no-auto-resume, 오류/빈 상태, 접근성 | 모든 PR |
| integration | 외부 파일 가져오기 → 내부 복사/SQLite → 실제 preferences adapter로 code 정책 저장 → fake engine 재생/진행 저장 → 앱 트리 폐기·DB 재개방 → 설정·다음 구간 복원/완료 → 내부 복사 삭제 | 모든 PR의 단일-launch iOS Simulator suite |
| screenshot integration | 합성 fixture로 빈 목록 → 문서 목록 → reader → 설정 → 개인정보 화면 재현과 PNG capture | 모든 PR의 같은 iOS Simulator suite, RC 자산 생성 시 host driver |
| platform TTS smoke | 설치된 오프라인 음성, 한국어·영어 완료, stop 취소와 callback 불변식 | 각 RC의 Android/iOS 실제 기기에서 opt-in 실행 |
| 실제 기기 | OS TTS, 파일 선택기, lifecycle, interruption, 장시간 재생 | 릴리스 후보 |

### 5.1 Markdown compiler 필수 fixture

`test/fixtures/`에 아래 파일을 둔다.

- `plain.md`: 일반 문단
- `headings-and-lists.md`: 중첩 목록 포함
- `links-images.md`: label 유무와 image alt 유무
- `code.md`: fenced/indented/inline code
- `table.md`: 빈 cell, 정렬 구문 포함
- `frontmatter-html.md`: YAML, HTML, script/style
- `korean-long.md`: 구두점이 적은 긴 한국어
- `emoji-unicode.md`: emoji, 조합 문자, CJK
- `empty.md`
- `large.md`: 제한 근처 크기

각 fixture는 compiler 출력의 전체 문자열 snapshot보다 `kind`, 순서, 핵심 텍스트, 최대 길이를 검증한다. 포맷 변경마다 의미 없는 snapshot 갱신이 발생하지 않게 한다.

### 5.2 상태 머신 필수 테스트

- `play` 중복 호출은 engine `speak` 한 번
- 일시정지 후 재개는 같은 세그먼트이며, range progress 미지원 엔진에서는 세그먼트 처음부터 재생
- stop 뒤 늦게 도착한 completion callback 무시
- 문서 A 재생 중 문서 B를 열면 A callback 무시
- 한 세그먼트 실패는 한 번만 재시도 후 error
- 마지막 세그먼트 완료 시 completed와 progress 저장
- 음성이 사라졌을 때 locale 기본 음성 폴백
- 저장 음성이 network 연결을 요구하거나 현재 locale과 다를 때 선택을 지우고 locale 기본 음성으로 폴백

### 5.3 TTS adapter 필수 테스트

- stop 뒤 새 발화를 시작한 다음 이전 발화의 `cancelled` 또는 `completed`가 늦게 도착해도 새 발화에 귀속하지 않음
- 명시적 `speak()`가 기존 발화를 자동 정지한 경우에도 이전 terminal을 먼저 소모하고 다음 발화 callback을 보존함
- plugin이 발화를 동기적으로 거부하거나 호출 예외를 내면 해당 callback slot을 제거해 다음 정상 발화 callback을 가로막지 않음
- Android `TextToSpeech`의 `ERROR_NOT_INSTALLED_YET`, network/timeout, output, service, synthesis와 invalid request 숫자를 app-owned code로 정규화
- 알 수 없는 숫자와 callback 문자열은 `platform_speech_error`로 축소하고 원문을 event/UI에 노출하지 않음
- 정규화한 code마다 사용자가 취할 수 있는 다음 행동을 한국어 메시지로 제공

### 5.4 파일 처리 필수 테스트

- 경로 traversal 문자가 있는 파일명 정규화
- 동일 이름의 다른 파일 충돌 없음
- SHA-256이 같은 파일은 기존 문서를 재사용하고, 내부 복사본이 유실됐으면 검증된 재입력으로 atomic 복원한 뒤 성공하며 복원 실패 시 metadata·최근 열람 시각을 유지
- 복사 중 오류 시 임시 파일 정리
- DB transaction 실패 시 고아 파일 정리
- 프로세스 종료로 남은 safe-ID `.md.part`와 metadata 없는 `.md`는 시작 시 정리하고 metadata가 있는 완성본과 예상 밖 entity는 유지
- production repository는 startup recovery 완료 뒤에만 반환하고, recovery와 backend close가 함께 실패하면 close를 한 번 재시도하면서 최초 recovery 오류를 보존
- repository provider를 factory 대기 중 dispose하면 나중에 생성된 instance를 닫고 반환하지 않으며, teardown close 실패는 한 번 재시도하고 unhandled async error를 남기지 않음
- 손상된 authoritative document row는 명시적 corruption 오류로 시작 복구를 중단하고 metadata·내부 파일을 자동 삭제하지 않음
- 내부 복사본 누락, metadata와 다른 크기·SHA-256, NUL 또는 invalid UTF-8은 열기 전에 app-owned corruption으로 거부하고 metadata·progress·파일·최근 열람 시각을 유지
- storage layout을 위반하는 document/progress write model은 SQLite mutation 전에 app-owned invalid code로 거부하고 기존 row를 변경하지 않음
- 삭제는 앱 내부 복사본만 대상으로 함
- metadata 삭제 전 실패는 staged 파일을 rollback하고, metadata commit 뒤 물리 정리 실패는 논리 삭제 성공과 재시작 복구 대상으로 유지
- 앱 저장소 하위 디렉터리·파일·삭제 staging 경로의 symbolic link를 거부하고 외부 대상이 읽히거나 변경되지 않음
- invalid UTF-8, NUL byte, 크기 제한

### 5.5 문서 목록 controller 필수 테스트

- 동시에 시작한 import 요청은 진행 중인 작업을 공유하고 시스템 picker를 한 번만 호출
- picker 대기 중 provider를 dispose해도 선택이 끝난 뒤 폐기된 notifier state를 갱신하지 않음
- 느린 초기 load나 이전 reload가 더 최신인 목록 snapshot을 덮어쓰지 않음
- import/delete 뒤 최신 목록 재조회가 실패하면 loading에 고착되지 않고 error state 게시

### 5.6 Reader controller 비동기 경계 필수 테스트

- repository provider가 준비되기 전에 dispose되면 문서 open을 시작하지 않음
- 문서 open 대기 중 dispose되면 preferences load를 시작하지 않음
- preferences load 대기 중 dispose되면 compiler/provider를 다시 읽지 않음
- 설정 저장 대기 중 dispose되면 stale notifier state를 쓰지 않고 session/engine 정리

### 5.7 저장 progress 무결성 필수 테스트

- 음수 segment index/offset, 0/1 이외 completed 값과 잘못된 타입을 domain model로 전달하지 않음
- DateTime 지원 범위를 벗어난 timestamp는 문서 저장소 전체 오류 대신 progress 없음으로 폴백
- 손상 progress 폴백 뒤에도 문서 metadata는 유지되고 다음 정상 저장으로 같은 row 복구

### 5.8 Reader 설정 영속화 필수 테스트

- locale·voice·속도·음높이·code 정책 저장은 versioned payload 한 key mutation으로 완료
- payload가 없으면 기존 다중 key 설정을 읽어 업그레이드 호환 유지
- payload가 존재하지만 malformed 또는 미지원 version이면 stale legacy 값을 사용하지 않고 기본값 폴백
- voice 선택 제거와 유효 범위/NaN 폴백이 payload round trip에서도 유지

## 6. Fake와 platform 검증

`FakeSpeechEngine`은 테스트가 원하는 순서로 이벤트를 발생시킬 수 있어야 한다.

```dart
final class FakeSpeechEngine implements SpeechEngine {
  final calls = <SpeechUtterance>[];
  final _events = StreamController<SpeechEngineEvent>.broadcast();

  void complete(String utteranceId) {
    _events.add(SpeechEngineEvent.completed(utteranceId));
  }

  void fail(String utteranceId, String code) {
    _events.add(SpeechEngineEvent.failed(utteranceId, code));
  }
}
```

실제 plugin adapter의 짧은 회귀 검사는 릴리스 후보의 Android/iOS 실제 기기에서 명시적으로 활성화한다.

```bash
flutter test \
  --dart-define=MARKSPEAK_PLATFORM_TTS_SMOKE=true \
  integration_test/platform_tts_smoke_test.dart \
  -d <physical-device-id>
```

이 테스트는 플랫폼 voice ID, 이름과 locale의 유효성·고유성을 확인하고, `network_required`가 아닌 한국어/영어 음성을 명시 선택한다. stop은 started 뒤 단 하나의 cancelled terminal만 허용하며, 고정 문장 완료는 terminal 중복과 progress 범위 오류를 거부하고 제품 정책과 같이 한 번만 재시도한다. 실패 보고에는 정규화된 app-owned code만 사용해 plugin 원문이나 숫자가 test/UI 경계를 넘지 않는지도 확인한다. 기본 실행에서는 skip해 일반 CI의 Simulator/Emulator callback을 실제 기기 증거로 오인하지 않게 한다. callback 통과는 가청 출력, 비행기 모드 또는 장시간 안정성을 증명하지 않으므로 아래 수동 표를 대체하지 않는다.

다만 fake가 통과해도 실제 OS 동작은 증명되지 않는다. 다음 항목은 Android/iOS 각각 실제 기기에서 확인한다.

- 설치된 음성 목록의 필드 차이
- 한국어/영어 locale 전환
- range progress 지원 여부와 stop 후 callback 순서
- Bluetooth 이어폰 연결/해제
- 다른 앱 음악 재생 중 audio focus
- 전화, 알람, Siri/Google Assistant interruption
- 화면 잠금과 앱 background 전환 시 실제 동작

## 7. 수동 릴리스 테스트 표

| 시나리오 | Android | iOS | 기대 결과 |
| --- | --- | --- | --- |
| 첫 설치/권한 | 실제 기기 | 실제 기기 | 불필요한 전체 저장소 권한을 요구하지 않음 |
| 콜드 스타트 5회 | 중급 실제 기기 | 중급 실제 기기 | 앱 아이콘 실행부터 문서 목록 표시까지 median·최악값을 기록하고 2초 목표와 비교 |
| 로컬/클라우드 공급자 파일 선택 | Files | Files/iCloud Drive | 선택한 파일을 가져옴 |
| 내부 문서 삭제 | 원본 provider에서 재확인 | 원본 provider에서 재확인 | 앱 내부 복사·metadata·progress만 삭제되고 외부 원본은 유지 |
| 최근 문서/진행 표시 | 실제 기기 | 실제 기기 | 제목·시각·파일 크기·이어 들을 위치가 맞고 최근 문서가 위에 표시 |
| Markdown 구조와 code 청취 | headings/list/link/image/code/table fixture | 같은 fixture | 화면 구조와 발화 순서가 정책과 일치하고 code 설정 변경이 반영 |
| 5 MiB 문서 가져오기 | 저사양 실제 기기 | 저사양 실제 기기 | 종료·ANR 없이 reader가 열리고 import-to-first-speech와 peak memory 기록 |
| 한국어/영어 오프라인 TTS | 실제 기기 | 실제 기기 | 비네트워크 음성을 명시 선택해 두 언어가 들리고 completion callback 수신 |
| 30분 연속 한국어 재생 | 실제 기기 | 실제 기기 | 크래시·중복 발화 없음 |
| 앱 전환 | 실제 기기 | 실제 기기 | foreground 이탈 시 한 번만 일시정지하고 복귀 뒤 자동 재생하지 않으며, 사용자가 명시적으로 재개 가능 |
| 프로세스 종료 후 재실행 | 실제 기기 | 실제 기기 | 마지막 완료 세그먼트 복원 |
| 음성 데이터 없음 | 가능한 기기 | 가능한 기기 | 설치/설정 방법 안내 |
| 다크 모드/큰 글자 | 실제 기기 | 실제 기기 | 잘림 없이 핵심 제어 가능 |
| 화면 리더 | TalkBack | VoiceOver | 버튼 목적과 상태를 읽음 |
| 오프라인 | 비행기 모드 | 비행기 모드 | 가져온 문서 재생 가능 |
| 지원 최소 OS 설치 | release branch 최소 Android | release branch 최소 iOS | 설치·실행·파일 선택·reader 진입 성공, 정확한 최소 버전 기록 |
| release privacy 재검토 | release AAB와 merged manifest | archive와 embedded framework | 권한·SDK·전송·Store 설문이 실제 artifact와 일치 |

## 8. 성능과 관측

MVP에 외부 분석 SDK를 넣지 않는다. 개발 빌드의 로컬 structured log만 사용한다.

기록할 수 있는 값:

- import 단계별 소요 시간
- Markdown byte 크기와 생성된 segment 개수
- 첫 발화 시작까지 걸린 시간
- engine error code
- 상태 전이와 session generation

기록하지 않을 값:

- 원문, 발화 텍스트
- 전체 파일 경로와 파일명
- 사용자의 음성 선택을 개인 식별 정보와 결합한 데이터

성능 검증:

```bash
flutter test
dart run tool/benchmark_large_document.dart --sizes-mib=1,5
dart run tool/benchmark_large_document.dart \
  --sizes-mib=1 \
  --max-compile-ms=5000 \
  --max-event-loop-delay-ms=250
flutter test integration_test/import_and_play_test.dart -d <simulator-udid>
flutter build appbundle --release
flutter build ipa --release
```

첫 benchmark 명령은 1 MiB와 최대 허용 크기인 5 MiB의 측정값을 JSON Lines로 기록한다. 두 번째 benchmark 명령은 CI 회귀 게이트다. 1 MiB 합성 문서의 총 컴파일 5초와 최대 이벤트 루프 지연 250ms는 사용자 체감 성능 보장이 아니라, 호출 isolate에서 약 0.6초 동안 동기 파싱하던 구현이 재유입되는 것을 잡는 넉넉한 회귀 한도다. 입력은 메모리에서 결정적으로 생성하며 출력에는 Markdown 본문, 파일명이나 경로를 포함하지 않는다. 실제 기기에서는 import부터 첫 발화까지의 시간도 별도로 기록한다.

서명된 non-debuggable Android 릴리스 후보를 설치한 뒤 저장소 루트에서 process-cold Activity 표시 기준값을 수집할 수 있다.

```bash
ADB_BIN=/absolute/path/to/adb \
  scripts/measure-android-cold-start.sh <physical-device-id>
```

도구는 launcher intent와 `am start -W -S`를 기본 5회 실행해 `TotalTime`의 median·최악값, 기기·OS·앱 버전과 2초 median 목표 비교를 출력한다. debug 설치본, 미부팅·미설치 기기, 잘못된 activity와 누락·비정상 timing은 실패시킨다. 2초 초과는 숨기지 않고 `median_target_met=false`로 기록하며 측정 명령 자체는 성공한다. Emulator에서 실행하면 `emulator_baseline_not_release_qa`로 표시한다.

이 값의 끝점은 Android가 보고한 Activity 표시이며 비동기 저장소 로딩 뒤 문서 목록이 눈에 보이는 시점은 아니다. 따라서 NFR-001 완료 근거로 단독 사용하지 않는다. Android는 실제 기기 화면에서 문서 목록 준비까지 별도로 관찰하고, iOS도 실제 기기에서 같은 5회 median·최악값을 기록한다.

iOS build는 macOS와 signing 구성이 필요하다. 로컬에서 signing 없이 가능한 검증과 스토어용 archive 검증을 구분한다.

## 9. 접근성 검증

- 재생/일시정지 아이콘에 현재 상태가 포함된 semantic label 제공
- 최소 터치 영역과 대비 확인
- 시스템 text scaling에서 문서 본문과 player bar가 겹치지 않음
- 색만으로 재생/오류 상태를 구분하지 않음
- focus 순서가 문서 제목 → 본문 → player 제어 순으로 자연스러움
- TalkBack/VoiceOver가 읽는 동안 앱 TTS와 충돌하는 경험을 확인하고, 필요하면 앱 TTS를 자동 일시정지

Flutter의 Accessibility Guideline API를 widget test에 포함하고 실제 화면 리더 테스트를 별도로 한다.

```bash
flutter test test/accessibility/accessibility_contract_test.dart
```

자동 계약은 빈/채워진 문서 목록, reader light/dark, 읽기 설정과 개인정보 화면에서 다음을 검사한다.

- `labeledTapTargetGuideline`: 조작 가능한 semantics node의 목적 label
- `androidTapTargetGuideline`: 최소 48×48 logical pixel
- `iOSTapTargetGuideline`: 최소 44×44 logical pixel
- `textContrastGuideline`: Flutter가 평가하는 WCAG text contrast
- 시스템 글자 크기 200%에서 문서 목록 → reader → 설정 → 개인정보 화면의 핵심 제어 접근과 layout exception 없음

자동 matcher는 실제 focus 순서, 발음, rotor/heading 탐색, TalkBack/VoiceOver가 앱 TTS와 동시에 동작할 때의 audio focus를 증명하지 않는다. 이 항목은 양 플랫폼 실제 기기 QA에서 별도로 확인한다.

## 10. PR 완료 조건

```bash
cd app
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test --coverage
flutter build appbundle --debug
```

추가 조건:

- 새 동작에 테스트가 있음
- 사용자 동작이나 설계가 바뀌면 docs도 갱신
- plugin 변경이면 Android/iOS 최소 1회 빌드
- integration 흐름 변경이면 iOS Simulator에서 `integration_test/import_and_play_test.dart` 통과
- screenshot 흐름이나 자산 변경이면 iOS Simulator 또는 전용 Android 15 Pixel 2 AVD에서 `integration_test/store_screenshot_test.dart`, `ruby scripts/test-store-screenshots.rb`를 통과하고 모든 candidate를 원본 해상도로 육안 확인
- release 설정 변경이면 `bash scripts/check-android-release-signing.sh`, `bash scripts/test-android-release-signing-check.sh`, `ruby scripts/test-ios-simulator-test-runner.rb`, `bash scripts/test-release-contract.sh`, `bash scripts/test-artifact-size.sh`, `bash scripts/test-android-release-privacy.sh`, `ruby scripts/test-store-graphics.rb`, `ruby scripts/test-store-metadata.rb`, `ruby scripts/test-store-screenshots.rb`, `ruby scripts/test-documentation.rb`, `ruby scripts/test-requirement-traceability.rb`, `ruby scripts/test-sensitive-files.rb`, `bundle exec fastlane lanes`, `bash scripts/test-fastlane-contract.sh` 통과. release AAB를 만들었으면 `bash scripts/check-android-artifact-size.sh <aab>`도 통과
- app icon 변경이면 `swiftc -typecheck scripts/generate-app-icons.swift`, `ruby scripts/test-app-icon-assets.rb`, Android와 iOS build를 통과하고 20px/원형/adaptive mask와 Google Play full-square/dynamic-mask preview를 육안 확인
- store feature graphic 변경이면 `swiftc -typecheck scripts/generate-store-graphics.swift`, `ruby scripts/test-store-graphics.rb`를 통과하고 원본 및 Play Console preview에서 safe area·잘림·아이콘 중복을 육안 확인
- iOS build/privacy 변경이면 macOS에서 `bash scripts/test-ios-app-privacy.sh`와 생성된 `Runner.app`에 대한 `bash scripts/check-ios-app-privacy.sh <app-bundle>` 통과
- store 문구나 개인정보 동작 변경이면 앱 내 안내 test, 공개 HTML, `store/metadata.json`을 함께 갱신하고 제출 전 실제 binary/SDK 기준으로 설문을 다시 검토
- P0 요구사항이나 검증 근거를 바꾸면 `docs/09-requirement-traceability.md`의 전체 매핑과 digest를 검토
- Markdown 문서를 바꾸면 `ruby scripts/test-documentation.rb`로 code fence, repository-local link와 heading anchor를 검사
- 임시 TODO에 이슈 번호 또는 명확한 이유가 있음
- secret, keystore, `.p8`, `.p12`, provisioning profile이 Git에 없음

## 11. 공식 참고 자료

- [Flutter 테스트 개요](https://docs.flutter.dev/testing/overview)
- [Flutter integration test](https://docs.flutter.dev/testing/integration-tests)
- [Flutter 접근성 테스트](https://docs.flutter.dev/ui/accessibility/accessibility-testing)
- [Flutter Android 릴리스 빌드](https://docs.flutter.dev/deployment/android)
- [Flutter iOS 릴리스 빌드](https://docs.flutter.dev/deployment/ios)
