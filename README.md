# MarkSpeak 개발 가이드

Markdown 파일을 가져와 기기의 내장 TTS로 읽어 주는 Android/iOS 앱을 만들기 위한 실행 문서 세트다. 기본 구현은 Flutter 단일 코드베이스이며, 서버·회원가입·외부 음성 API 없이 동작하는 경량 앱을 목표로 한다.

## 결론부터

- 앱 코드: Flutter/Dart
- 음성: Android TextToSpeech, iOS AVSpeechSynthesizer를 감싼 `SpeechEngine`
- Markdown 처리: AST 파싱 후 의미 단위 발화 세그먼트로 변환
- 저장: 가져온 `.md` 파일의 앱 내부 복사본 + SQLite 메타데이터
- 상태 관리: Riverpod
- 배포: GitHub Actions + fastlane
- 자동 배포 범위: 태그 생성 시 Google Play Internal + TestFlight
- 프로덕션 출시: GitHub Environment 승인 후 수동 승격
- MVP 범위: 포그라운드 재생. 앱이 비활성화되거나 background로 이동하면 일시정지하고 복귀 뒤 사용자가 직접 재개한다. 화면 잠금·백그라운드 연속 재생과 잠금 화면 제어는 실제 기기 검증을 마친 뒤 1.1에서 제공

서버를 먼저 만들지 않는다. 이 앱의 핵심 가치는 문서 가져오기, Markdown을 자연스럽게 읽는 규칙, 안정적인 재생/재개다. 동기화나 클라우드 TTS는 사용자가 생긴 뒤 별도 기능으로 판단한다.

## 현재 개발 상태

- Flutter 3.44.6 / Dart 3.12.2로 `app/` 프로젝트를 초기화했다.
- Milestone 0의 온디바이스 TTS spike, Milestone 1의 AST 기반 발화 컴파일러, Milestone 2의 `PlaybackSession`, Milestone 3의 문서 가져오기·SQLite 저장소, Milestone 4의 문서 라이브러리·리더 UI가 들어 있다.
- 재생 상태 머신은 중복 play 직렬화, pause/resume, 이전/다음 이동, 문서 전환 generation 보호, 1회 오류 재시도, 세그먼트 완료 진행 저장, locale 기본 음성 폴백을 처리한다. 설정·정지 실패로 엔진 안전성이 불명확하면 제어를 차단하고 새 stop·설정이 성공한 뒤에만 복구한다.
- TTS adapter는 플랫폼이 거부한 locale·voice·속성 설정과 `stop()` 결과를 명시적 실패로 처리하고, Android의 문자열 `network_required` 값을 정규화하며 `notInstalled` 음성을 설치 목록에서 제외한다. 저장된 voice가 온라인 전용이거나 현재 locale과 다르면 선택을 지우고 같은 locale의 시스템 기본 음성으로 폴백한다. Android의 음성 데이터·network·output·service·synthesis·invalid request 오류도 app-owned code와 행동 가능한 한국어 안내로 정규화하며 plugin 원문은 노출하지 않는다. 실제 callback을 검사하는 opt-in 한국어·영어 스모크 테스트도 제공한다.
- 문서 저장소는 최대 5 MiB, 엄격한 UTF-8과 NUL 검증, SHA-256 중복 판정, 원자적 내부 복사, 최근 정렬, 진행 복원, 외부 원본과 분리된 삭제 및 중단된 삭제 복구를 처리한다. 손상된 파생 progress는 문서를 유지한 채 처음부터 재생으로 폴백한다.
- 문서 목록 controller는 동시 가져오기를 하나의 picker/import 작업으로 합치고, 폐기 뒤 상태 갱신과 느린 이전 load의 최신 목록 덮어쓰기를 차단한다.
- reader controller는 초기 저장소·문서·설정·compile 대기 중 화면이 폐기되면 다음 I/O와 engine 생성을 중단하고 폐기된 provider를 다시 읽지 않는다.
- reader 설정 다섯 값은 versioned payload 한 key로 저장해 다중 key 부분 적용을 막고, 기존 다중 key 설정은 업그레이드 호환용으로 읽는다.
- Markdown compiler는 UTF-8 기준 1 MiB 이상 문서를 별도 Dart isolate에서 처리한다. CI는 합성 1 MiB 문서의 총 컴파일과 UI 이벤트 루프 지연 예산을 검사한다.
- 앱 화면은 파일 가져오기·empty/loading/error 상태, 최근 문서와 진행 위치, Markdown 미리보기, 재생 바, 음성·속도·코드 설정, 시스템 다크 모드와 큰 글자 접근성을 제공한다.
- 빈/채워진 문서 목록, 리더 light/dark, 설정과 개인정보 화면은 Flutter 접근성 지침의 label·Android/iOS tap target·text contrast 계약과 200% 글자 전체 흐름 테스트를 통과한다. 실제 TalkBack/VoiceOver와 앱 TTS 충돌 검증은 남아 있다.
- PR과 `work`/`main` push에서 format, analyze, test coverage, Android debug AAB, iOS Simulator 통합 테스트와 build를 검증하는 GitHub Actions CI가 들어 있다.
- Android release 빌드는 upload key 설정이 완전할 때만 서명되며, 키 파일이나 값이 하나라도 없으면 debug key로 폴백하지 않고 실패한다.
- stable SemVer tag는 검증·서명 뒤 Play Internal과 TestFlight로만 보내며, production workflow는 required reviewer, QA 확인, 정확한 store build 번호를 모두 요구하고 iOS 자동 공개를 금지한다. 실제 store 자격 증명 연결과 첫 업로드는 아직 남아 있다.
- 앱 정보 화면과 정적 HTML에 개인정보·삭제·지원 경계를 제공하고 ko-KR store 문구 길이를 자동 검사한다. release AAB는 52,133,909-byte 기준선보다 5 MiB 넘게 증가하면 CI와 beta에서 차단한다.
- 문서와 음성 파동을 결합한 1024px App Store/iOS RGB 아이콘, 512px Google Play RGBA listing 아이콘, Android legacy·round·adaptive·monochrome 아이콘을 의존성 없는 결정적 생성기와 자산 계약으로 관리한다.
- Google Play 필수 1024×500 feature graphic도 같은 팔레트의 글자 없는 CoreGraphics 원본으로 생성하고, opaque sRGB·중앙 safe area 계약과 육안 검토로 관리한다.
- P0의 FR 12개와 NFR 8개는 자동 테스트·build 계약 또는 실제 기기 QA에 연결하며, CI가 Markdown code fence·local link·heading anchor, 요구사항 digest·누락·중복·깨진 근거, Git 추적 민감 파일과 production log allowlist 변경을 차단한다.
- 합성 Markdown fixture만 사용하는 screenshot integration test와 host driver가 빈 목록, 문서 목록, reader, 읽기 설정, 개인정보 화면을 재현한다. iOS 6.9-inch와 Android 1080×1920 후보 5장씩을 생성했으며 실제 RC 재캡처·승인은 남아 있다.
- Android applicationId와 iOS Bundle ID는 `com.woori.markspeak`로 확정했다.
- Android Kotlin namespace와 iOS test bundle ID도 같은 식별자 계층으로 통일했다.
- GitHub 저장소와 Actions 계정은 `dldnfl1357`을 사용한다.

완료 범위, 검증 근거, 출시 차단 요소와 다음 작업은 [개발 진행 현황](docs/07-development-status.md)에 시점별로 기록한다.

개발 명령은 `app/`에서 실행한다.

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
dart run tool/benchmark_large_document.dart --sizes-mib=1,5
flutter build appbundle --debug
```

부팅된 Android Emulator 또는 iOS Simulator에서 파일 복사·SQLite·reader, production preferences adapter의 코드 읽기 정책 저장, fake TTS·진행 저장, 앱 트리 폐기와 DB 재개방 뒤 설정·다음 구간 복원, 내부 복사 삭제를 잇는 통합 테스트를 실행한다. 실제 OS 프로세스 종료·재실행은 릴리스 기기에서 별도로 확인한다.

```bash
flutter test integration_test/import_and_play_test.dart -d <device-id>
flutter test integration_test/store_screenshot_test.dart -d <simulator-udid>
# CI와 같은 iOS 단일 app launch 검증
ruby ../scripts/run-ios-simulator-test.rb \
  --timeout-seconds 600 \
  <simulator-udid> \
  integration_test/ios_ci_suite_test.dart
```

서명된 non-debuggable Android 릴리스 후보의 process-cold Activity 표시 시간을 기본 5회 측정한다. 결과는 document-list 준비 완료가 아닌 Android `TotalTime` 진단값이므로 실제 화면 기준 NFR 판정을 대체하지 않는다.

```bash
ADB_BIN=/absolute/path/to/adb \
  scripts/measure-android-cold-start.sh <physical-device-id>
```

실제 Android/iOS 릴리스 후보 기기에서는 오프라인 음성을 명시적으로 선택해 고정 한국어·영어 완료 callback과 stop 취소 계약을 검사한다. 이 테스트는 기본 실행과 CI에서는 skip되며, Simulator/Emulator 통과만으로 실제 기기나 가청 출력을 완료 처리하지 않는다.

```bash
flutter test \
  --dart-define=MARKSPEAK_PLATFORM_TTS_SMOKE=true \
  integration_test/platform_tts_smoke_test.dart \
  -d <physical-device-id>
```

서명 재료가 없는 상태에서 release 빌드가 안전하게 차단되는지는 저장소 루트에서 확인한다.

```bash
bash scripts/check-android-release-signing.sh
bash scripts/test-android-release-signing-check.sh
bash scripts/test-release-contract.sh
bash scripts/test-artifact-size.sh
bash scripts/test-android-release-privacy.sh
ruby scripts/test-android-cold-start.rb
ruby scripts/test-ios-simulator-test-runner.rb
ruby scripts/test-app-icon-assets.rb
ruby scripts/test-store-graphics.rb
ruby scripts/test-store-metadata.rb
ruby scripts/test-store-screenshots.rb
bundle exec fastlane lanes
bash scripts/test-fastlane-contract.sh
```

## 문서 지도

1. [제품 요구사항](docs/01-requirements.md)
2. [코드 아키텍처](docs/02-architecture.md)
3. [개발 및 검증](docs/03-development-and-validation.md)
4. [스토어 배포 자동화](docs/04-release-automation.md)
5. [개발 순서와 완료 조건](docs/05-implementation-plan.md)
6. [리스크 및 의사결정 기록](docs/06-risks-and-decisions.md)
7. [개발 진행 현황](docs/07-development-status.md)
8. [스토어 제출 준비 기록](docs/08-store-submission.md)
9. [P0 요구사항 추적성](docs/09-requirement-traceability.md)

AI 코딩 도구용 파일:

- `AGENTS.md`: Codex가 자동으로 읽는 저장소 규칙
- `CLAUDE.md`: `AGENTS.md`를 가져오는 Claude Code 진입점
- `prompts/start-with-codex.md`: Codex 첫 작업 프롬프트
- `prompts/start-with-claude-code.md`: Claude Code 첫 작업 프롬프트

## 예상 저장소 구조

이 문서 폴더 자체를 새 Git 저장소로 사용하고 Flutter 앱은 `app/` 아래에 생성한다. 문서를 보존하면서 초기화하기 위한 구조다.

```text
markspeak/
├── AGENTS.md
├── CLAUDE.md
├── README.md
├── docs/
├── prompts/
├── app/                    # flutter create로 생성
├── fastlane/               # 공통 Fastfile, 선택 사항
└── .github/workflows/      # CI 및 배포
```

## 시작 방법

### Codex

1. 이 폴더에서 Git 저장소를 만든다.
2. Codex CLI를 실행한다.
3. `prompts/start-with-codex.md` 내용을 첫 프롬프트로 전달한다.

```bash
git init
codex
```

Codex는 저장소 루트의 `AGENTS.md`를 자동으로 읽는다. 공식 문서도 `AGENTS.md`를 저장소의 지속적인 빌드·검증·리뷰 지침으로 권장한다.

### Claude Code

1. 이 폴더에서 Git 저장소를 만든다.
2. Claude Code를 실행한다.
3. `prompts/start-with-claude-code.md` 내용을 첫 프롬프트로 전달한다.

```bash
git init
claude
```

Claude Code는 `CLAUDE.md`를 읽고, 그 파일에서 `AGENTS.md`를 가져온다. 두 도구에 같은 규칙을 중복 작성하지 않는다.

## 먼저 결정할 값

코딩을 시작하기 전에 아래 값만 실제 값으로 바꾼다.

| 항목 | 예시 | 비고 |
| --- | --- | --- |
| 앱 표시 이름 | MarkSpeak | Android/iOS와 앱 UI에 동일하게 적용 |
| Flutter 프로젝트명 | `markdown_voice` | snake_case |
| Android applicationId | `com.woori.markspeak` | 출시 후 변경 불가에 가깝다 |
| iOS Bundle ID | `com.woori.markspeak` | Apple Developer에 등록 |
| 지원 언어 | 한국어, 영어 | MVP UI는 한국어 우선 |
| 최소 OS | 프로젝트 생성 시점의 Flutter 지원 범위 | 출시 직전 재확인 |

패키지 ID를 `com.example`로 출시하면 안 된다. 본인 소유 도메인의 역순이나 고유한 식별자를 사용한다.

## 권장 1차 출시 범위

- `.md`, `.markdown` 파일 가져오기
- 문서 목록, 삭제, 최근 열기
- Markdown 미리보기
- 재생/일시정지/정지, 이전/다음 발화 단위 이동
- 음성·언어·속도 선택
- 코드 블록 건너뛰기 기본값과 읽기 옵션
- 문서별 마지막 재생 위치 복원
- 다크 모드와 기본 접근성
- Android/iOS 실제 기기 스모크 테스트
- Play Internal, TestFlight 자동 업로드

다음 기능은 첫 출시에서 제외한다.

- 계정, 서버 동기화, 결제, 광고
- PDF/EPUB/웹페이지 읽기
- 생성형 AI 요약 또는 번역
- 클라우드 TTS
- 완전한 백그라운드 재생과 잠금 화면 미디어 제어

## 공식 참고 자료

- [Flutter 앱 아키텍처 가이드](https://docs.flutter.dev/app-architecture/guide)
- [Flutter 테스트 개요](https://docs.flutter.dev/testing/overview)
- [Flutter Android 릴리스](https://docs.flutter.dev/deployment/android)
- [Flutter iOS 릴리스](https://docs.flutter.dev/deployment/ios)
- [Codex AGENTS.md 안내](https://learn.chatgpt.com/docs/agent-configuration/agents-md)
- [Claude Code CLAUDE.md 안내](https://code.claude.com/docs/en/memory)
