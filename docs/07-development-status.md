# 07. 개발 진행 현황

> 기준일: 2026-07-21 (Asia/Seoul)
>
> 전체 상태: MVP 기능 코드는 구현됐고, 출시 안정화와 실제 기기 검증은 진행 중이다.

이 문서는 현재 구현과 검증 근거를 기록하는 시점형 스냅샷이다. 제품 목표와 완료 조건은 [제품 요구사항](01-requirements.md), [아키텍처](02-architecture.md), [개발 및 검증](03-development-and-validation.md), [릴리스 자동화](04-release-automation.md), [구현 계획](05-implementation-plan.md), [리스크 및 결정](06-risks-and-decisions.md)을 기준으로 한다.

## 1. 요약

### 2026-07-21 후속 체크포인트

| 항목 | 현재 상태 |
| --- | --- |
| 최근 완료 구현 | 외부 Markdown Simulator 스모크가 특정 `README.md` 제목을 전제해 문서의 “임의 파일” 계약과 어긋나던 문제를 수정했다. 전달되지 않은 입력과 명시적으로 전달된 0바이트 Markdown을 구분하고, 가져온 본문 전체와 외부 원본 bytes 보존을 비교한다. |
| 자동 검증 기준선 | Dart 64개 파일 format, analyze, unit/widget 166개와 Android debug AAB가 통과했다. iPhone 17 Pro Simulator에서 기존 fixture 제목과 무관한 한국어 Markdown 및 0바이트 Markdown이 production file selector adapter·SQLite·내부 복사·AST compile·삭제를 통과했고 외부 원본을 보존했다. |
| 출시 상태 | 실제 Android/iPhone이 연결되지 않아 실제 기기 TTS·가청·오프라인·접근성·장시간 QA는 실행하지 못했다. 출시 불가 판정을 유지한다. |
| 다음 실행 작업 | Android/iPhone 실제 기기를 연결해 platform TTS smoke와 cold-start·접근성·interruption을 검증한다. |

### 2026-07-19 후속 체크포인트

| 항목 | 현재 상태 |
| --- | --- |
| 최근 완료 구현 | `flutter_tts` callback 소유권 경합을 FIFO slot으로 수정한 뒤, iOS release archive가 검출한 Flutter 기본 1px launch placeholder를 제거했다. 앱 아이콘과 같은 결정적 CoreGraphics 소스가 MarkSpeak 전용 96/192/288px launch image를 생성하고 크기·alpha·storyboard 연결을 계약으로 고정한다. |
| 자동 검증 기준선 | Flutter 3.44.6/Dart 3.12.2에서 Dart 63개 파일 format, analyze, unit/widget 166개, 전체 line coverage 90.62%, 1 MiB benchmark, Android debug/release AAB, iOS 단일-launch suite 2개·platform TTS smoke 2개·Simulator build, release·privacy·문서·자산 계약이 모두 통과했다. 로컬 unsigned iOS release archive도 App Settings Validation과 전용 launch asset 검증을 통과했다. |
| 출시 상태 | 자동 게이트는 통과했지만 실제 Android/iPhone이 연결되지 않았고 GitHub Pages, store credential, `production` environment도 준비되지 않아 출시 불가 판정을 유지한다. |
| 원격 CI 상태 | [실행 29651577368](https://github.com/dldnfl1357/markspeak/actions/runs/29651577368)은 iOS debug connection timeout으로 실패했지만, 재실행 [29652450669](https://github.com/dldnfl1357/markspeak/actions/runs/29652450669)은 release configuration·Android 품질/릴리스·iOS 단일-launch suite·unsigned Simulator build·스토어 자산·privacy 검사를 모두 통과했다. |
| 다음 실행 작업 | Android/iOS 실제 기기에서 TTS callback 순서·가청·오프라인 smoke와 cold-start·접근성·interruption을 검증한 뒤 Pages와 Internal/TestFlight 업로드를 진행한다. |

### 2026-07-18 체크포인트

| 항목 | 현재 상태 |
| --- | --- |
| 최근 완료 구현 | `fdbc0c3`에서 iOS integration 명령의 bounded timeout·timeout-only 초기화·1회 재시도를 추가했고, `934d33c`에서 두 번째 app launch만 반복 실패한 원격 증거에 따라 import와 screenshot 계약을 `ios_ci_suite_test.dart` 한 app launch로 결합했다. |
| 자동 검증 기준선 | Dart 63개 파일 format 통과, `flutter analyze` 경고 없음, `flutter test` 160개 통과, Android debug AAB, release·문서·민감정보 계약, runner 모의 계약, 로컬·원격 iOS 단일-launch suite 2개 테스트와 [최종 CI 세 job](https://github.com/dldnfl1357/markspeak/actions/runs/29628525473) 통과다. |
| 출시 상태 | MVP 기능, 로컬 자동 검증과 GitHub-hosted CI는 완료됐다. 실제 Android/iOS 기기, 실제 서명·Internal/TestFlight 업로드는 아직 검증되지 않았다. |
| 원격 CI 상태 | `29624557143`이 signing 결함을 검출했고 `29624927859`는 세 job 모두 통과했다. `29625507392`와 bounded runner 실행 `29627545886`이 iOS VM 연결 flake를 첫/두 번째 app launch로 분리했다. 단일-launch suite를 반영한 [실행 29628525473](https://github.com/dldnfl1357/markspeak/actions/runs/29628525473)은 release configuration 40초·Android 4분 49초·iOS 10분 52초로 세 job 모두 통과했다. |
| 다음 실행 작업 | Store Console에서 listing 자산을 검토하고 실제 RC screenshot·실제 기기 TTS/cold-start/접근성 QA를 진행한다. 계정 준비가 끝나면 Pages와 Internal/TestFlight 업로드를 검증한다. |

원격 CI, 실제 기기와 store 작업의 근거는 서로 대체하지 않는다.

### 누적 구현·검증 요약

- 문서 가져오기부터 Markdown 표시, 온디바이스 TTS 재생, 진행 위치 복원까지 MVP 핵심 흐름이 구현됐다.
- Markdown compiler, playback state machine, 문서 저장소, reader UI와 개인정보 안내를 unit/widget 테스트 166개로 검증했다.
- UTF-8 1 MiB 이상 Markdown 컴파일을 별도 Dart isolate로 분리했고, 결정적 1/5 MiB benchmark와 CI 응답성 예산으로 UI isolate 동기 파싱 재유입을 차단한다.
- Android release candidate의 process-cold Activity 표시 `TotalTime`을 기본 5회 측정해 median·최악값을 기록하는 도구를 추가했다. debug·미설치·비정상 timing은 실패시키고 Emulator와 실제 기기 근거를 구분한다. 이 값은 문서 목록 준비 완료가 아니므로 NFR-001 실제 기기 QA를 대체하지 않는다.
- 빈/채워진 문서 목록, reader light/dark, 설정과 개인정보 화면은 Flutter의 label·Android/iOS tap target·text contrast 지침을 통과하며 200% 글자 핵심 흐름도 자동 검증한다.
- Android Emulator와 iOS Simulator import 통합 테스트 1개가 외부 원본 파일 import, 앱 내부 복사와 SQLite, production preferences adapter의 코드 읽기 정책, AST 발화, fake TTS 진행 저장, 앱 트리 폐기와 DB 재개방 뒤 설정·다음 구간 복원, 완료와 앱 내부 복사 삭제를 한 흐름으로 검증한다. 테스트 전 설정은 종료 시 원복하며, 실제 OS 프로세스 종료·재실행은 실제 기기 gate로 유지한다.
- opt-in 외부 Markdown 스모크는 임의 파일의 실제 바이트를 Simulator 내부에 쓰고 production `FileSelectorDocumentPicker` adapter·SQLite·내부 복사·AST compiler·삭제를 통과시킨다. 본문을 특정 제목에 묶지 않고 명시적인 0바이트 입력도 실행한다. 프로젝트 `README.md` 13,201바이트를 iPhone 17 Pro Simulator에서 113개 발화 구간으로 컴파일했고, 일반 앱 화면 표시와 진행 위치 `segment_index=4` 저장을 확인했다. 네이티브 document picker 탭 자체는 수동 경계로 유지한다.
- opt-in platform TTS smoke는 설치된 비네트워크 한국어·영어 voice, 완료 callback과 stop 취소 불변식을 실제 adapter로 검사한다. iOS Simulator의 2개 callback 테스트는 통과했지만 실제 기기·가청 출력 근거는 아니며, Android AVD의 한국어 Google TTS 서비스 오류도 숨기지 않고 검출한다.
- Android `TextToSpeech`의 음성 데이터·network·output·service·synthesis·invalid request 숫자 오류는 app-owned code로 정규화한다. 알 수 없는 callback은 `platform_speech_error`로 축소하고, UI에는 plugin 원문 대신 복구 행동을 안내한다.
- 설정 또는 stop 실패로 기존 발화 종료가 불확실하면 `PlaybackSession`이 준비 상태를 해제해 재생·이전·다음 명령과 UI 제어를 차단한다. 새 `open()`에서 stop과 설정이 모두 성공해야 복구하며, 플랫폼 정리 실패에도 app-owned stream을 닫는다.
- Flutter lifecycle을 app-owned 이벤트로 바꿔 앱이 inactive/background/detached가 되면 현재 발화를 한 번만 pause한다. foreground 복귀 뒤에는 자동 재생하지 않고 사용자가 명시적으로 재개한다.
- 설정 저장 중 reader가 dispose되는 경합을 재현했고, compile·session open·로컬 저장의 각 비동기 경계에서 현재 provider/session을 확인해 폐기된 notifier state를 쓰지 않고 취소하도록 수정했다.
- reader 초기화의 repository 준비·문서 open·설정 load 대기 중 dispose 경합도 재현했다. 모든 provider 의존성을 첫 `await` 전에 캡처하고 각 단계 뒤 폐기를 확인해 다음 I/O·compile·engine 생성을 시작하지 않는다.
- 문서 목록에서 동시 import가 picker를 두 번 실행하고, 느린 초기/이전 load가 최신 snapshot을 덮어쓰며, picker 완료 뒤 폐기된 notifier를 갱신하는 경합을 재현했다. 진행 중 import를 공유하고 모든 목록 load를 generation으로 구분해 최신 결과만 게시하며 dispose 뒤 state 갱신을 중단한다.
- SQLite progress row의 음수 위치·잘못된 completed/type·범위 밖 timestamp가 문서 접근 전체를 막는 문제를 재현했다. progress를 domain model로 만들기 전에 검증해 손상된 파생 row만 무시하고, 다음 정상 저장으로 자동 복구한다.
- reader 설정 다섯 key를 순차 저장할 때 중간 실패로 일부 값만 바뀌는 문제를 재현했다. versioned JSON payload 한 key로 commit하고, payload가 없을 때만 legacy 다중 key를 읽으며 malformed/미지원 version은 기본값으로 복구한다.
- 앱 지원 저장소 안의 symbolic link를 통해 외부 경로를 쓰고 읽고 삭제 staging할 수 있는 문제를 재현했다. 모든 파일 작업에서 기존 하위 경로 구성요소를 링크 추적 없이 검사하고 `unsafe_local_path`로 실패시켜 외부 대상과 내부 원본을 보존한다.
- metadata 삭제가 성공한 뒤 staged 파일 정리만 실패하면 이미 사라진 문서를 오류로 반환해 화면에 남기는 문제를 재현했다. metadata 제거를 논리적 commit point로 두고 정리 실패는 durable staging 상태로 남겨 같은 중단 삭제 복구가 다음 시작에 마무리한다.
- repository와 database가 backend close 전에 closed flag를 고정해 첫 종료 실패 뒤 handle 정리를 재시도하지 못하는 문제를 재현했다. 논리적 접근 차단과 물리적 close 완료를 분리해 실패한 종료는 재시도하고, 동시 database close는 한 in-flight 작업을 공유한다.
- startup recovery 실패 뒤 backend close도 실패하면 정리 오류가 최초 복구 오류를 가리는 문제를 재현했다. production repository는 복구 완료 뒤에만 반환하고, 실패 정리는 최대 두 번 시도하되 최초 recovery 오류와 stack trace를 보존한다.
- repository provider가 factory를 기다리는 동안 앱 scope가 폐기되면 나중에 생성된 handle을 닫지 못하고, 정상 생성 뒤 close 실패도 unhandled async error로 남는 문제를 재현했다. dispose hook을 첫 `await` 전에 등록하고 하나의 cleanup future로 생성·폐기 경합을 합쳐 close를 최대 두 번 시도한다.
- import 중 프로세스가 atomic rename 전후에 종료되면 safe-ID `.md.part` 또는 metadata 없는 `.md`가 영구 잔류하는 문제를 확인했다. repository 시작 시 관리 대상 일반 파일만 metadata snapshot과 대조해 orphan을 staging 삭제하고 정상 복사본과 예상 밖 entity는 유지한다.
- SQLite document row의 타입은 맞지만 ID/경로/표시명/hash/크기/timestamp/encoding 값이 손상된 경우 release에서 잘못된 문서로 통과할 수 있는 문제를 차단했다. authoritative metadata는 `database_corrupt_document`로 fail-closed하고 row·내부 파일을 자동 삭제하지 않으며, 공통 storage layout이 import와 복구의 ID/경로 규칙을 한곳에서 소유한다.
- nonempty assert만 통과한 traversal ID, 불일치 경로, 잘못된 hash/encoding Document와 storage ID가 아닌 progress가 SQLite mutation까지 도달하는 문제를 재현했다. insert/upsert 전에 같은 storage layout invariant로 검사해 `database_invalid_document`/`database_invalid_progress`로 거부하고 기존 row를 변경하지 않는다.
- 같은 hash metadata가 남아 있지만 앱 내부 복사본이 유실된 문서를 다시 가져오면 깨진 기존 항목만 반환하는 문제를 재현했다. 중복 성공 전에 내부 복사본을 확인하고 검증된 재입력을 기존 경로에 atomic 복원하며, 복원 실패 시 최근 열람 시각과 metadata를 유지한다.
- 같은 hash metadata와 내부 파일이 모두 있지만 복사본 내용이 손상된 경우 재가져오기가 손상 파일을 그대로 성공 처리하고 최근 열람 시각까지 갱신하는 문제를 재현했다. 중복 성공 전에 열기와 같은 무결성 검사를 수행하고 검증 완료 재입력으로 복구한다. 복원 rename 실패 시 기존 손상 파일·metadata·progress·최근 순서를 보존한다.
- 가져오기 뒤 앱 내부 파일의 크기나 같은 길이 본문이 바뀌어도 `openDocument`가 정상 문서로 읽고 최근 열람 시각을 갱신하는 문제를 재현했다. 열기 전에 존재·크기·NUL·SHA-256·UTF-8을 metadata와 대조하고, 손상 시 `corrupt_document_copy`와 삭제 후 원본 재가져오기 안내를 반환하면서 metadata·progress·파일·최근 순서를 보존한다.
- 앱 내부 복사본이 비정상적으로 커진 경우 기존 무결성 검사가 전체 파일을 먼저 메모리에 올리는 문제를 차단했다. file adapter의 길이 조회를 먼저 수행해 metadata 불일치와 5 MiB 상한 초과를 byte read 전에 거부하고, oversized 회귀 테스트에서 본문 read 0회와 metadata·파일·최근 열람 시각 보존을 확인한다.
- 길이 사전 조회와 실제 `readAsBytes` 사이에 내부 파일이 커지면 사전 검사를 우회해 커진 전체 파일을 할당할 수 있는 경합을 차단했다. unbounded read 계약을 제거하고 `sizeBytes + 1` 범위의 stream만 읽어 초과를 탐지하며, repository가 이를 `corrupt_document_copy`로 정규화해 metadata·progress·최근 순서를 보존한다.
- progress backend read가 실패해 reader 초기화는 중단됐는데 `openDocument`가 먼저 최근 열람 시각을 갱신해 실패한 문서를 목록 최상단으로 올리는 부분 성공을 재현했다. 본문과 progress의 read-only 단계를 모두 마친 뒤 recency를 쓰도록 순서를 바꿔 파일·metadata·progress·최근 순서를 보존한다.
- atomic rename 실패 뒤 임시 파일 삭제까지 실패하면 cleanup 예외가 `file_write_failed`/`file_restore_failed` 또는 app-owned move 오류를 가리는 문제를 차단했다. best-effort cleanup으로 최초 오류와 기존 destination을 보존하고, 남은 safe-ID `.part`는 실제 database 재개방을 포함한 다음 repository startup에서 정리한다.
- 중복 복사본 복구가 `exists` 결과에 따라 create와 replace를 선택해 검사 직후 파일 상태가 바뀌면 충돌 또는 missing 오류가 날 수 있는 경합을 제거했다. file store는 destination을 선조회하지 않는 atomic restore 한 연산으로 누락이면 생성하고 존재하면 교체하며, 별도 existence query를 interface에서 제거해 repository가 TOCTOU 분기를 다시 만들지 못하게 한다.
- 중복 복사본 restore는 성공했지만 recency metadata write가 실패한 부분 성공에서 정상 파일을 손상 상태로 rollback하지 않고 `database_write_failed`를 보존한다. 같은 source 재시도는 repaired copy를 검증해 restore 호출을 1회로 유지하면서 기존 ID·progress와 문서 row 하나를 보존하고 recency만 갱신한다.
- recency 실패 직후 실제 SQLite handle과 repository를 닫고 production startup recovery로 재개방해도 metadata가 있는 repaired `.md`는 orphan으로 오판되지 않고 유지된다. 재개방 뒤 중복 import도 restore 누계 1회를 유지하며 기존 progress와 row 하나를 보존하고 recency를 완료한다.
- 기본 `DateTime.now()`의 microsecond가 성공 응답에는 남지만 SQLite INTEGER 재조회에서는 millisecond 아래가 사라지는 불일치를 재개방 테스트로 재현했다. repository clock을 UTC millisecond로 정규화해 반환 document와 authoritative row의 `lastOpenedAt`을 정확히 일치시켰다.
- UTC clock의 서로 다른 microsecond 값을 최초 import·중복 import·open에 차례로 주입해 `importedAt` 보존, 각 `lastOpenedAt`의 millisecond 절삭, UTC 여부와 즉시 재조회 row의 정확한 동등성을 한 집중 테스트로 고정했다.
- P0의 FR 12개와 NFR 8개를 자동 test·checker·build 또는 실제 기기 QA에 연결했다. 요구사항 행 digest, ID 누락·중복·순서와 repository-local 근거 경로를 CI 계약으로 고정한다.
- Git tracked/untracked documentation 18개의 fenced code, local link와 Markdown heading anchor를 CI에서 검사한다. compiler fixture는 의도적으로 malformed Markdown과 미존재 asset을 포함하므로 제품 문서 corpus에서 분리한다.
- Git 추적 대상의 signing·service-account·environment 파일과 private-key 본문을 차단하고, production Dart logging은 원문·파일명·경로를 포함하지 않는 metadata-only 진단 1곳만 allowlist한다.
- 저장된 voice가 network 연결을 요구하거나 현재 locale과 다르면 plugin 상태를 바꾸기 전에 거부하고, `PlaybackSession`이 locale 기본 음성으로 폴백하며 controller가 저장 선택을 지운다. 설정 UI는 온라인 전용 음성을 표시하되 선택할 수 없게 한다.
- 별도 store screenshot 통합 테스트가 합성 문서만 사용해 빈 라이브러리, 문서 목록, reader/player, 읽기 설정, 개인정보/지원 화면을 결정적으로 캡처한다. iPhone 6.9-inch 1320×2868과 Android 1080×1920 후보를 플랫폼별 5개 생성·검증했다.
- Android debug AAB와 iOS Simulator 앱은 로컬에서 빌드된다.
- PR CI, Android release signing의 fail-closed 경로, 잠긴 Fastlane, stable tag 기반 Play Internal/TestFlight workflow와 승인형 production 승격 workflow를 로컬 `work`에 병합하고 검증했다.
- 앱 안의 개인정보/지원 안내, 한국어·영어 정적 개인정보처리방침과 지원 페이지, ko-KR store 문구 초안, release artifact 크기 및 Android/iOS privacy 회귀 게이트를 구현했다.
- 글자 없는 문서·음성 파동 앱 아이콘을 단일 CoreGraphics 소스에서 생성하고 iOS 전체 catalog, Android legacy·round·adaptive·monochrome 자산, 1024px App Store master와 512px Google Play listing 자산에 적용했다.
- 같은 생성기가 iOS launch image의 1x/2x/3x raster를 만들고 storyboard가 96-point MarkSpeak mark와 앱 배경색을 사용하도록 고정했다. Flutter release archive의 기본 launch placeholder 경고가 사라졌으며 자산 크기·alpha와 storyboard 연결을 CI 계약으로 검증한다.
- Google Play 필수 1024×500 feature graphic도 글자 없는 결정적 CoreGraphics 자산으로 생성하고 opaque sRGB·중앙 safe-area 계약과 원본 해상도 육안 검토를 통과시켰다.
- GitHub CLI 자격 증명에 `workflow` scope를 승인한 뒤 토큰을 명령 범위 `GH_TOKEN`으로만 전달해 누적 `work`를 push했다. 최초 원격 CI가 fresh checkout의 signing 검사 결함을 찾았고, Flutter 진입점 수정 뒤 세 job 전체 통과로 닫았다.
- 동일 workflow code를 사용한 후속 원격 CI가 iOS Xcode build 완료 뒤 debug connection 무응답으로 30분을 소진하는 flake를 드러냈다. integration 명령을 별도 process group으로 실행하고 timeout일 때만 120초 전체 예산 안에서 ephemeral Simulator를 shutdown/erase/boot한 뒤 정확히 1회 재시도한다. 이 보강은 두 번째 app launch가 초기화 전후 다시 멈출 때 21분 41초 안에 `124`로 실패시켜 자원 상한과 원인을 명확히 했다.
- 원격 로그에서 첫 app launch의 import flow는 통과하고 이후 screenshot app launch만 두 번 연속 Flutter unified-log/VM service 발견 전에 멈춘 것을 확인했다. CI와 beta는 두 계약을 `ios_ci_suite_test.dart`에 함께 등록해 한 app launch와 한 VM connection에서 순서대로 실행한다. 실제 로컬 Simulator에서 Xcode build 15.3초 뒤 두 테스트가 총 11초에 연속 통과했다. suite 전체는 600초로 제한하며 일반 실패·자식의 자체 `124`·복구 실패·두 번째 timeout·CI 취소 신호는 재시도하지 않고 그대로 실패한다.
- 최종 원격 실행에서도 단일-launch suite가 첫 시도에 Xcode build 107.9초, import와 screenshot 본문 2개 통과까지 총 4분 10초로 완료됐다. 후속 unsigned iOS build, 결정적 store 자산 재생성, embedded privacy manifest 검사까지 성공해 새 workflow의 원격 gate를 닫았다.
- GitHub Pages는 아직 게시되지 않았고 `store/metadata.json`은 `ready_for_submission: false`다. GitHub의 `production` environment와 store credential도 아직 없으므로 모든 실제 제출·업로드는 의도대로 대기 상태다.
- Android/iOS 실제 기기 콜드 스타트, TTS, TalkBack/VoiceOver, 30분 연속 재생, 실제 store key 서명과 beta 업로드는 남아 있다.

상태 표기:

- **완료**: 구현과 현재 범위의 자동 검증이 끝났다.
- **진행**: 코드는 있으나 원격 CI, 실제 기기 또는 출시 검증이 남았다.
- **대기**: 계정, 서명 재료, 실제 기기처럼 저장소 밖 준비가 먼저 필요하다.

## 2. 저장소 스냅샷

| 항목 | 현재 값 |
| --- | --- |
| 공개 저장소 | [dldnfl1357/markspeak](https://github.com/dldnfl1357/markspeak) |
| 기본 브랜치 | `main` |
| `main` 커밋 | `53c73bf` `feat: initialize Markspeak core` |
| 원격 통합 브랜치 | `origin/work` — 현재 `work`와 동기화 예정 |
| 로컬 통합 브랜치 | `work` — TTS callback 소유권 경합 수정과 검증 포함 |
| iOS 단일-launch suite 병합 | `faab0b7` `merge: stabilize iOS integration launch` |
| iOS CI timeout runner 병합 | `9cf5790` `merge: bound iOS simulator integration tests` |
| iOS CI timeout 복구 커밋 | `fdbc0c3` `fix(ci): recover hung iOS simulator tests` |
| iOS CI 단일-launch 커밋 | `934d33c` `fix(ci): run iOS integration flows in one launch` |
| CI signing 수정 커밋 | `93adff2` `fix(ci): use Flutter signing check entrypoint` |
| release CI 커밋 | `f920f11` `ci(release): add mobile quality gates and signing guard` |
| integration 구현 커밋 | `c2eafec` `test(integration): cover import playback and safe deletion` |
| release 자동화 커밋 | `2dcbbf3` `ci(release): add guarded beta and production workflows` |
| store readiness 커밋 | `4e4c112` `feat(release): add store readiness safeguards` |
| app icon 커밋 | `b844224` `feat(release): add production app icon assets` |
| store screenshot 커밋 | `5e30495` `feat(release): automate store screenshot candidates` |
| Google Play icon 커밋 | `a3b19f8` `feat(release): add Google Play listing icon` |
| Google Play feature graphic 커밋 | `5782945` `feat(release): add Google Play feature graphic` |
| Android store screenshot 커밋 | `4b31de1` `feat(release): capture Android store screenshots` |
| large-document 성능 커밋 | `c0bcfca` `perf(reader): isolate large Markdown compilation` |
| 접근성 계약 커밋 | `8edda86` `fix(accessibility): expose reader as document text` |
| platform TTS 검증 커밋 | `2641e84` `fix(tts): validate platform voice support` |
| 오프라인 voice 보호 커밋 | `cbbf3a1` `fix(tts): enforce offline voice selections` |
| TTS 오류 정규화 커밋 | `4ddd78b` `fix(tts): normalize platform speech failures` |
| P0 요구사항 추적성 커밋 | `ed0bdbd` `test(release): enforce P0 requirement traceability` |
| 문서 무결성 커밋 | `179e7ed` `test(docs): enforce Markdown integrity` |
| 재실행 진행 복원 커밋 | `270fc04` `test(integration): verify progress restoration after relaunch` |
| 재실행 설정 복원 커밋 | `f2deeac` `test(integration): restore reader settings across relaunch` |
| Android 콜드 스타트 측정 커밋 | `77f49cd` `test(performance): add Android cold-start measurement contract` |
| 재생 실패 안전성 커밋 | `22fa47c` `fix(playback): block unsafe recovery after engine failures` |
| foreground lifecycle 커밋 | `c38766e` `fix(playback): pause when app leaves foreground` |
| 설정 dispose 안전성 커밋 | `0b216f8` `fix(reader): cancel settings updates after disposal` |
| 문서 목록 비동기 안전성 커밋 | `bf67b19` `fix(documents): prevent async library state races` |
| reader 초기화 dispose 안전성 커밋 | `7301551` `fix(reader): cancel disposed initialization work` |
| 손상 progress 복구 커밋 | `302d278` `fix(storage): ignore corrupt playback progress` |
| 설정 단일 쓰기 커밋 | `7dbac73` `fix(settings): commit preferences in one write` |
| 저장 경로 격리 커밋 | `e28cfe7` `fix(storage): reject symbolic-link path escapes` |
| 삭제 정리 복구 커밋 | `12738e6` `fix(storage): defer post-commit delete cleanup` |
| 저장소 종료 수명주기 커밋 | `6a81dd5` `fix(storage): make failed closes retryable` |
| 중단 import 복구 커밋 | `e18612e` `fix(storage): recover interrupted imports` |
| 손상 document metadata 보호 커밋 | `3ab6eab` `fix(storage): reject corrupt document metadata` |
| DB write invariant 커밋 | `65ec926` `fix(storage): validate database write models` |
| 중복 import 복사본 복구 커밋 | `5e3a205` `fix(storage): repair missing duplicate copies` |
| repository 초기화 오류 보존 커밋 | `c02f351` `fix(storage): preserve startup recovery failures` |
| repository provider dispose 안전성 커밋 | `70eace7` `fix(storage): close disposed repository providers` |
| 내부 문서 복사본 무결성 커밋 | `2e36bed` `fix(storage): verify internal copies on open` |
| 내부 복사본 크기 사전 검사 커밋 | `eb70033` `fix(storage): preflight internal copy sizes` |
| 손상 중복 복사본 재입력 복구 커밋 | `2fffd55` `fix(storage): repair corrupt duplicate copies` |
| 내부 복사본 bounded read 커밋 | `66857ef` `fix(storage): bound internal copy reads` |
| 문서 열기 side-effect 순서 커밋 | `ce73293` `fix(storage): defer recency until open reads complete` |
| atomic cleanup 원인 오류 보존 커밋 | `c06cab2` `fix(storage): preserve atomic operation failures` |
| atomic 중복 복사본 복원 커밋 | `0bfff52` `fix(storage): make duplicate restore atomic` |
| 중복 복사본 복원 재시도 커밋 | `d1e36ea` `test(storage): verify duplicate repair retries` |
| 중복 복사본 재개방 복원력 커밋 | `f8c9038` `fix(storage): stabilize duplicate retries across restart` |
| document timestamp 정밀도 커밋 | `9864f04` `test(storage): lock document timestamp precision` |
| 2026-07-18 진행 체크포인트 커밋 | `b3c7d27` `docs(status): add July 18 progress checkpoint` |
| 원격 Actions 실행 | [29624557143](https://github.com/dldnfl1357/markspeak/actions/runs/29624557143) signing 결함 검출, [29624927859](https://github.com/dldnfl1357/markspeak/actions/runs/29624927859) 세 job 통과, [29625507392](https://github.com/dldnfl1357/markspeak/actions/runs/29625507392) iOS 첫 launch 무응답, [29627545886](https://github.com/dldnfl1357/markspeak/actions/runs/29627545886) 두 번째 launch bounded timeout 검출, [29628525473](https://github.com/dldnfl1357/markspeak/actions/runs/29628525473) 단일-launch 세 job 통과 |

`work`는 reader UI 이후 release 자동화, 통합 테스트, store 자산, 성능·접근성·TTS·저장소 안정화 계약을 마일스톤 단위로 병합했다. 2026-07-18 GitHub CLI 자격 증명에 `workflow` scope를 승인해 누적 변경을 처음 원격에 반영했고, 최초 CI가 ignored Gradle wrapper에 의존한 signing 검사 결함을 검출했다. `93adff2`에서 실제 Flutter release 진입점과 독립 회귀 테스트로 수정한 뒤 원격 CI 세 job이 통과했다. 이후 iOS debug connection 무응답을 bounded runner로 제한했고, 원격 실패가 두 번째 app launch에 집중된다는 증거에 따라 두 integration 계약을 한 suite entrypoint로 결합해 원격 세 job을 다시 통과했다. `main`에는 reader UI 이후의 릴리스 안정화 변경이 아직 합쳐지지 않았다.

현재 로컬 개발 사이클의 중심 파일:

- `.github/workflows/ci.yml`: release 설정 계약, 앱 품질, release AAB 크기/Android privacy, iOS Simulator 통합 및 privacy 검사를 분리한 PR 및 `work`/`main` push 게이트
- `.github/workflows/release-beta.yml`: `main`의 stable SemVer tag만 Play Internal과 TestFlight로 보내는 beta workflow
- `.github/workflows/promote-production.yml`: required reviewer, QA 확인, 정확한 store build 번호를 요구하는 수동 승격 workflow
- `Gemfile`, `Gemfile.lock`, `fastlane/`: Fastlane 2.237.0과 전이 gem checksum, fail-closed store lane
- `scripts/release-contract.sh`, `scripts/test-release-contract.sh`, `scripts/test-fastlane-contract.sh`: tag/build/rollout 입력과 lane 사전조건 계약
- `app/android/app/build.gradle.kts`: Android upload signing과 누락 차단
- `app/android/key.properties.example`: 로컬 서명 설정 예시
- `scripts/check-android-release-signing.sh`, `scripts/test-android-release-signing-check.sh`: fresh checkout의 Flutter release 진입점에서 서명 재료 누락을 차단하고 예상 오류·무관 오류·거짓 성공을 구분하는 계약
- `scripts/run-ios-simulator-test.rb`, `scripts/test-ios-simulator-test-runner.rb`: iOS integration 명령의 process-group timeout, timeout-only Simulator 초기화·1회 재시도, 일반 실패·복구 실패·취소 신호 fail-closed 계약
- `app/integration_test/ios_ci_suite_test.dart`: import/relaunch와 합성 screenshot 상태 계약을 한 iOS app/VM connection에 순서대로 등록해 반복 launch의 unified-log discovery flake를 줄이는 CI·beta entrypoint
- `scripts/check-android-artifact-size.sh`, `scripts/check-android-release-privacy.sh`: AAB 크기 예산과 merged manifest 권한/network 회귀 차단
- `scripts/measure-android-cold-start.sh`, `scripts/test-android-cold-start.rb`: release candidate process-cold Activity 표시 5회 측정과 debug·기기·activity·timing fail-closed 계약
- `scripts/check-ios-app-privacy.sh`: built app의 usage-description key와 embedded privacy manifest 회귀 차단
- `app/ios/ExportOptions.plist`, `app/ios/Runner.xcodeproj`: readonly match 기반 manual App Store signing 설정
- `app/integration_test/import_and_play_test.dart`: 실제 SQLite/file/preferences adapter와 fake TTS를 잇고 앱 트리 폐기·DB 재개방 뒤 설정·다음 구간 복원을 확인하는 Android/iOS 통합 흐름
- `app/lib/features/playback/application/playback_session.dart`, `app/lib/features/reader/presentation/reader_controller.dart`, `app/lib/features/playback/data/flutter_tts_speech_engine.dart`, 관련 unit/widget 테스트: plugin 설정·정지 거부, Android network flag·미설치 voice 필터, online/locale 불일치 선검증, Android 숫자 오류 정규화, unsafe recovery 차단, foreground lifecycle pause, reader 초기화·설정 저장 중 controller disposal 취소와 dispose stream 정리 계약
- `app/lib/features/documents/presentation/document_list_controller.dart`, `app/test/features/documents/presentation/document_list_controller_test.dart`: in-flight import 공유, 최신 목록 load generation, 초기 build 순서 역전과 provider disposal 안전성 계약
- `app/lib/features/documents/data/document_database.dart`, `app/test/features/documents/data/document_database_test.dart`: schema migration, progress cascade·재개방, document/progress mutation 전 write invariant, authoritative document row fail-closed 검증, 손상 progress row 격리/self-heal, close 실패 재시도·동시 호출 병합 계약
- `app/lib/features/documents/data/document_storage_layout.dart`: import ID, 내부 상대 경로, artifact 이름과 metadata 경로가 공유하는 단일 storage layout 계약
- `app/lib/features/documents/data/document_file_store.dart`, `app/test/features/documents/data/document_file_store_test.dart`: lexical containment와 기존 하위 경로 symbolic link 거부, 누락을 표현하는 길이 조회, unbounded API 없는 최대 `limit + 1` byte stream read, 생성 전용 atomic write와 존재 여부 선조회 없는 create-or-replace atomic restore, 이중 실패에서 원인 오류·destination 보존과 best-effort temporary cleanup, managed import artifact 열거와 삭제 staging/rollback/commit의 앱 저장소 경계 계약
- `app/lib/features/documents/data/local_document_repository.dart`, 관련 repository 테스트: 전체 byte read 전 내부 복사본 누락·metadata 크기 불일치·5 MiB 상한 사전 검증, stat/read 성장 경합의 bounded read와 이후 NUL·SHA-256·UTF-8 검증, 본문·progress read 뒤 recency write 순서, startup recovery 완료 뒤 instance 공개와 원인 오류 보존, 같은 hash 재입력 시 유실 또는 손상된 내부 복사본의 단일 atomic restore 선복구, restore/recency 부분 성공 뒤 durable repair와 동일 프로세스·SQLite 재개방 멱등 재시도, 반환/저장 document 시각의 UTC millisecond 정합성, 중단 import artifact와 delete staging 복구, metadata 삭제 전 rollback, 삭제 commit 뒤 staged 파일 정리 실패의 논리 성공, close 실패 뒤 접근 차단·재시도 계약
- `app/lib/providers.dart`, `app/test/providers_test.dart`: repository factory override, 생성 대기 중 dispose 뒤 late instance 정리, 생성·폐기 교차 시 단일 cleanup과 backend close 실패의 bounded retry 계약
- `app/lib/features/settings/data/shared_preferences_reader_preferences_store.dart`, 관련 unit/integration 테스트: versioned 단일 payload commit, legacy 다중 key 호환 load와 손상/미지원 payload 기본값 폴백 계약
- `app/lib/core/presentation/error_messages.dart`, `app/test/core/presentation/error_messages_test.dart`: 정규화된 TTS 오류별 행동 가능한 한국어 안내와 알 수 없는 code의 안전한 폴백
- `docs/09-requirement-traceability.md`, `scripts/test-requirement-traceability.rb`: P0 20개 항목의 자동·수동 근거, 요구사항 digest와 ID·경로 무결성 계약
- `scripts/test-documentation.rb`: Markdown parser fixture를 제외한 Git 문서 corpus의 code fence, repository-local link와 heading anchor 계약
- `scripts/test-sensitive-files.rb`: Git 추적 signing·credential/private-key 차단과 production log metadata allowlist
- `app/integration_test/platform_tts_smoke_test.dart`: 실제 adapter의 비네트워크 한국어·영어 완료와 stop callback을 검사하는 opt-in 실제 기기 gate
- `app/lib/features/reader/domain/markdown_speech_compiler.dart`, `app/tool/benchmark_large_document.dart`: 1 MiB 이상 isolate 분리, 동일 결과 계약과 1/5 MiB 처리량·이벤트 루프 지연 측정
- `app/test/accessibility/accessibility_contract_test.dart`: 주요 화면의 label, Android/iOS tap target, light/dark contrast와 200% 글자 전체 흐름 계약
- `app/integration_test/store_screenshot_test.dart`, `app/test_driver/store_screenshot_driver.dart`: production 앱 구성과 합성 fixture를 사용하는 결정적 store screenshot 흐름
- `app/lib/features/about/`, `store/metadata.json`: 앱 내 개인정보/지원 고지와 fail-closed store 문구 초안
- `scripts/generate-app-icons.swift`, `scripts/test-app-icon-assets.rb`, `store/assets/`: 결정적 아이콘 생성, raster alpha·크기·catalog·adaptive safe-zone 계약, App Store와 Google Play listing 원본
- `scripts/generate-store-graphics.swift`, `scripts/test-store-graphics.rb`: 결정적 Google Play feature graphic 생성과 크기·color type·sRGB·중앙 safe-area 계약
- `scripts/setup-android-store-emulator.sh`, `scripts/capture-android-store-screenshots.sh`, `scripts/capture-ios-store-screenshots.sh`, `scripts/normalize-store-screenshots.swift`, `scripts/test-store-screenshots.rb`, `store/screenshots/`: 고정 Android AVD 준비, 두 플랫폼 캡처·opaque RGB 정규화, store 규격 계약, manifest와 후보 파일
- `app/android/app/src/main/res/`, `app/ios/Runner/Assets.xcassets/AppIcon.appiconset/`: Android legacy·round·adaptive·monochrome 및 iOS platform icon 자산
- `docs/index.html`, `docs/privacy-policy.html`, `docs/support.html`: GitHub Pages 게시 예정 정적 정책·지원 페이지
- `.gitignore`: Android/iOS signing, service-account, environment credential 파일 차단
- `README.md`, `app/README.md`, `docs/03`부터 `docs/05`: 현재 릴리스 경로 반영
- `docs/07-development-status.md`, `AGENTS.md`: 진행 현황과 다음 작업의 인계 지점

## 3. 마일스톤 상태

| 마일스톤 | 상태 | 구현 근거 | 남은 완료 조건 |
| --- | --- | --- | --- |
| 0. 저장소와 위험 제거 | 진행 | Flutter 프로젝트, `com.woori.markspeak`, `SpeechEngine`, 설정 거부·network/missing/mismatched voice와 platform 숫자 오류를 app-owned code로 정규화하고 저장 선택을 안전하게 폴백하는 adapter/session, opt-in platform smoke | Android/iOS 실제 기기에서 한국어·영어 재생·가청 출력과 callback 순서 확인 |
| 1. Markdown compiler | 완료 | AST 기반 변환, 11개 fixture, 긴 한국어·Unicode·표·코드·HTML/YAML 처리, 1 MiB 이상 isolate와 성능 회귀 게이트 | 실제 문서 청취 피드백과 저사양 기기 5 MiB memory 측정으로 규칙·임계값 조정 |
| 2. Playback state machine | 완료 | 직렬 명령 처리, 중복 play 차단, pause/resume, stale callback generation, 1회 재시도, 진행 저장, 설정·정지 실패 뒤 unsafe recovery 차단과 재준비, foreground 이탈 pause/no-auto-resume | 실제 OS callback 지연과 lifecycle/interruption 검증 |
| 3. 파일과 문서 라이브러리 | 완료 | 파일 선택, 5 MiB 제한, 엄격한 UTF-8/NUL 검사, SHA-256 중복 및 유실·손상 내부 복사본의 단일 atomic restore 재입력 복구 정책, 열기 시 byte read 전 크기 상한/metadata 사전 검사와 stat/read 경합을 막는 bounded read 및 hash/content 무결성 검사, 본문·progress read 성공 뒤 recency write 순서, symbolic link 경로 이탈을 거부하는 atomic create/restore와 이중 실패 원인 보존·startup `.part` 정리, SQLite read/write invariant와 authoritative document 검증, startup recovery 선완료·원인 오류 보존, provider 생성·dispose 경합 정리, 중단 import artifact·손상 progress 격리와 self-heal, metadata commit 기준의 삭제 rollback·지연 정리 복구, 실패 후 재시도 가능한 repository/database close, Android/iOS의 앱 트리 폐기·DB 재개방 통합 검증 | Android Files와 iOS Files/iCloud 공급자 실제 기기 검증 |
| 4. Reader UI | 진행 | 문서 목록, empty/loading/error, 동시 import 병합·최신 load·dispose 경합 안전성, Markdown reader, player bar, versioned 단일 payload 음성·속도·음높이·코드 설정, reader 초기화와 설정 적용 중 dispose 취소 안전성, 다크 모드, 앱 내 개인정보/지원 고지, production preferences로 설정·진행을 복원하는 import-to-relaunch-to-completion 통합 테스트, 자동 label/tap target/contrast와 200% 글자 계약 | 실제 TalkBack/VoiceOver focus·발음·rotor와 앱 TTS 충돌 검증 |
| 5. 출시 안정화 | 진행 | GitHub-hosted CI 3개 job, iOS integration 단일-launch suite와 process-group timeout·timeout-only Simulator reset·1회 재시도, Markdown 문서 무결성, P0 20개 추적성·민감 파일/logging 계약, Android cold-start 측정 도구, 액션 SHA 고정, Android signing fail-closed, Fastlane lockfile, beta/production workflow, iOS manual signing, artifact 크기/privacy 계약, 공개 정책 HTML, ko-KR 문구 초안, platform/App Store/Google Play listing 아이콘, Google Play feature graphic 후보, 합성 fixture screenshot 자동화와 iOS/Android 후보 각 5개 | 실제 기기 cold-start, store preview 확인, 실제 RC 재캡처·승인, Pages 게시, GitHub environment와 실제 store credential, Internal/TestFlight 첫 업로드 |

## 4. 구현된 사용자 흐름

### 문서 가져오기와 보관

- `.md`와 `.markdown` 파일을 시스템 파일 선택기로 가져온다.
- 최대 5 MiB, 엄격한 UTF-8, NUL byte 차단을 적용한다.
- SHA-256이 같은 문서는 기존 문서를 다시 열고, 같은 이름의 다른 내용은 별도 문서로 저장한다.
- 같은 SHA-256의 기존 내부 복사본이 유실됐거나 손상됐으면 새로 선택한 검증 완료 입력을 existence 선조회 없는 atomic restore로 기존 앱 소유 경로에 생성 또는 교체한 뒤 문서를 연다.
- 외부 원본 대신 앱 내부 복사본을 사용한다.
- 앱 내부 복사본이 누락됐거나 metadata와 크기·SHA-256·content가 다르면 열지 않고, 목록에서 삭제 후 원본을 다시 가져오도록 안내한다. 크기 불일치나 5 MiB 상한 초과는 전체 본문 byte read 전에 거부하고, 실제 read도 metadata 크기에 1 byte만 더한 범위로 제한한다.
- 앱 저장소 하위 경로가 symbolic link면 읽기·쓰기·삭제를 거부하고 링크 대상을 따라가지 않는다.
- 시작할 때 중단된 `.md.part`와 metadata 없는 내부 `.md` orphan만 정리하고 정상 문서와 예상 밖 entity는 유지한다.
- 손상된 document metadata는 목록·시작 복구를 명시적으로 중단하고 해당 row와 내부 복사본을 보존한다.
- 앱에서 삭제하면 내부 복사본과 메타데이터만 지우고 외부 원본은 유지한다.
- 삭제 metadata가 커밋된 뒤 내부 staged 파일 정리가 실패해도 목록에서는 삭제를 완료하고 다음 시작에 물리 정리를 재시도한다.
- 동시에 들어온 가져오기 요청은 진행 중인 picker/import를 공유하며, 목록에는 가장 최신 load 결과만 반영한다.
- 손상된 저장 progress는 문서와 내부 복사본을 유지한 채 처음부터 재생으로 폴백하고 다음 정상 저장으로 복구한다.
- 문서 본문과 progress 조회를 모두 성공한 open만 최근 열람 순서를 갱신한다.

### Markdown 읽기

- Markdown AST를 제목, 문단, 목록, 인용, 코드, 표, 이미지 대체 텍스트 단위의 발화 세그먼트로 만든다.
- 링크는 label 또는 host만 읽고 전체 URL은 기본적으로 읽지 않는다.
- 코드 블록은 기본적으로 건너뛰며 설정에서 원문 읽기로 바꿀 수 있다.
- UTF-8 1 MiB 이상 입력은 같은 순수 컴파일 함수를 별도 Dart isolate에서 실행해 UI 이벤트 루프를 막지 않는다.
- reader는 링크를 자동 실행하지 않고 원격 이미지를 불러오지 않는다.

### 재생과 설정

- 재생, 일시정지, 정지, 이전/다음 세그먼트 이동을 제공한다.
- 문서 전환이나 stop 뒤 늦게 도착한 callback을 generation으로 격리한다.
- 마지막 완료 세그먼트와 음성, locale, 속도, 음높이, 코드 정책을 로컬에 저장한다.
- reader 설정은 한 versioned payload로 함께 저장하고 payload가 없는 기존 설치에서는 legacy key를 읽는다.
- 선택한 음성이 사라졌거나 network 연결을 요구하거나 현재 locale과 다르면 저장 선택을 지우고 같은 locale의 기본 음성으로 폴백한다.
- Android platform 오류는 원시 숫자·문자열 대신 app-owned code로 상태 머신에 전달하고, 최종 실패에는 음성 다운로드·오프라인 음성 선택·TTS 또는 오디오 설정 확인을 안내한다.
- 설정·정지 실패 뒤에는 재생과 queue 이동을 비활성화하고, 읽기 설정을 다시 적용해 stop·설정을 성공한 뒤에만 재개한다.
- 앱이 inactive/background/detached가 되면 현재 재생을 한 번만 일시정지하고, foreground 복귀 뒤 사용자가 직접 재개한다.
- reader 초기화 중 화면을 벗어나면 완료된 단계 뒤 폐기를 확인하고 다음 문서·설정·compile·engine 작업을 시작하지 않는다.
- 설정 적용 중 reader를 벗어나면 폐기된 화면 상태를 갱신하지 않고 작업 결과를 취소로 처리한다.

## 5. 검증 기록

### 2026-07-21 외부 Markdown 스모크 일반화

| 검증 | 결과 |
| --- | --- |
| 문서·테스트 계약 대조 | 문서는 임의 Markdown을 지원한다고 설명했지만 테스트가 `# MarkSpeak 개발 가이드` 제목과 첫 heading을 요구해 다른 문서를 거부하던 불일치 확인 |
| 임의 본문 iOS Simulator 통합 | `# 다른 문서` 한국어 입력이 production picker adapter·SQLite repository·내부 복사·AST compile·삭제를 통과하고 외부 원본 bytes를 보존함 |
| 빈 본문 iOS Simulator 통합 | compile-time 입력 누락 sentinel과 빈 base64를 구분해 0바이트 Markdown 가져오기·열기·compile·삭제 및 외부 원본 보존 통과 |
| `dart format --output=none --set-exit-if-changed .` | 64개 Dart 파일, 변경 0건 |
| `flutter analyze` | 문제 0건 |
| `flutter test` | 166개 테스트 통과 |
| `flutter build appbundle --debug` | `app-debug.aab` 생성 성공 |

### 2026-07-19 TTS callback 경합 수정

| 검증 | 결과 |
| --- | --- |
| 실패 재현 | stop 뒤 새 발화를 시작하고 이전 `speak.onCancel`을 전달하면 수정 전 새 발화가 `cancelled`로 잘못 종료됨을 확인 |
| `FlutterTtsSpeechEngine` adapter 계약 | 늦은 이전 cancel/complete 격리 2개, 자동 stop 뒤 callback drain 1개, plugin 거부·예외 slot 정리 2개를 포함한 17개 통과 |
| `dart format --output=none --set-exit-if-changed .` | 63개 Dart 파일, 변경 0건 |
| `flutter analyze` | 문제 0건 |
| `flutter test --coverage` | 166개 테스트 통과, 전체 line 2,030/2,240(90.62%), `FlutterTtsSpeechEngine` 136/143(95.10%) |
| 1 MiB Markdown benchmark | compile 616.972ms, 최대 event-loop 지연 3.896ms로 5,000ms/250ms 예산 통과 |
| Android debug AAB | `app-debug.aab` 75,546,873바이트 생성 성공 |
| Android release fail-closed·산출물 | credential 누락 차단 통과, 일회용 키 `app-release.aab` 52,715,972바이트 생성, 57,376,789바이트 상한과 release privacy manifest 통과. 일회용 키는 검증 직후 제거 |
| iOS Simulator 통합·빌드 | 단일-launch import/relaunch·screenshot 2개, 실제 plugin stop·한국어/영어 완료 smoke 2개, unsigned `Runner.app` 빌드와 4개 privacy manifest 통과. 가청 출력·실기기 근거로 사용하지 않음 |
| 릴리스·문서 계약 | cold-start runner, signing, tag/build/rollout, artifact size, Android/iOS privacy, Fastlane fail-closed, app icon·feature graphic·screenshot·metadata, Markdown 18개 문서, P0 20개 추적성, 민감정보/로그 계약 통과 |

### 2026-07-18 기준선

아래 결과는 로컬 환경에서 현재 작업 트리를 대상으로 확인했다.

| 검증 | 결과 |
| --- | --- |
| Flutter/Dart | Flutter 3.44.6, Dart 3.12.2 |
| `dart format --output=none --set-exit-if-changed .` | 63개 Dart 파일, 변경 0건 |
| `flutter analyze` | 문제 0건 |
| `flutter test` | 160개 테스트 통과 |
| `FlutterTtsSpeechEngine` adapter 계약 | Android 문자열 `network_required`의 `0`/`1` 정규화, `notInstalled` 제외, locale·voice·속성·stop 거부, online/locale 불일치 voice의 mutation 전 거부, Android 오류 숫자 정규화와 stop 실패 중 dispose stream 정리를 포함한 12개 통과 |
| TTS 오류 메시지 계약 | 정규화된 7개 오류 code의 행동 가능한 한국어 안내와 알 수 없는 code의 원문 비노출 폴백 1개 통과 |
| 재생 실패 복구 계약 | 설정·stop 실패 시 `isPrepared=false`, play/previous/next 차단, 새 open 성공 뒤 복구, session/adapter dispose 실패 중 stream 종료를 state machine unit 3개·adapter unit 2개·widget 1개로 검증 |
| foreground lifecycle 계약 | app-owned inactive/background/detached 이벤트가 한 번만 pause하고 foreground에서 자동 재생하지 않는 상태 머신 unit 1개, Flutter binding→reader controller→session 흐름 widget 1개 통과 |
| 설정 dispose 경합 계약 | 지연된 설정 저장 중 provider container를 dispose하면 적용 결과가 `false`이고 폐기된 notifier state 예외 없이 engine이 정리되는 controller unit 1개 통과. 수정 전 `Ref after disposed` 예외 재현 확인 |
| reader 초기화 dispose 경합 계약 | 지연된 repository provider 뒤 document open 미호출, 지연된 document open 뒤 preferences load 미호출, 지연된 preferences load 뒤 stale provider/compiler 미접근을 controller unit 3개로 검증. 수정 전 settings provider와 compiler provider에서 `UnmountedRefException` 재현 확인 |
| 문서 목록 비동기 경합 계약 | 동시 import의 picker 1회 공유, picker 대기 중 dispose 뒤 state 비갱신, 이전 reload와 초기 build의 최신 snapshot 비덮어쓰기, 최신 import 재조회 실패의 error state를 controller unit 5개로 검증. 수정 전 picker 2회 호출, `Ref after disposed`, 빈 초기 snapshot 역전 재현 확인 |
| 손상 progress 복구 계약 | 실제 SQLite에 음수 index·offset, `completed=2`, 비정수·DateTime 범위 밖 timestamp 5종을 주입해 progress 없음 폴백, 문서 metadata 유지와 다음 정상 저장 self-heal 1개 통과. 수정 전 `database_read_failed` 재현 확인 |
| 설정 단일 쓰기·호환 계약 | payload/voice 제거 round trip, legacy 다중 key load, invalid 값, malformed·미지원 payload 기본값 폴백과 backend mutation 1회 저장을 adapter unit 6개로 검증. 수정 전 두 번째 key 쓰기에서 부분 저장 실패 재현 확인 |
| 앱 저장 경로 격리 계약 | 하위 디렉터리 link를 통한 외부 쓰기, 파일 link를 통한 외부 읽기·삭제, `.trash` link를 통한 외부 staging을 adapter unit 4개로 검증. 수정 전 외부 파일 생성·읽기와 link 이동이 성공하던 것을 재현했고, 수정 뒤 `unsafe_local_path`와 외부 대상·내부 원본 보존을 확인 |
| 삭제 commit 정리 복구 계약 | metadata 삭제 뒤 `file_delete_commit_failed`를 주입해 문서·원본 경로가 논리적으로 사라지고 staged 파일이 남으며, 다음 복구에서 물리 정리가 완료되는 repository unit 1개 통과. 수정 전 이미 삭제된 문서가 오류를 반환하던 것을 재현 확인 |
| 저장소 close 수명주기 계약 | metadata/database backend close 실패 뒤 새 데이터 접근은 계속 차단하면서 후속 close가 실제 handle 정리를 재시도하고, 동시 database retry가 한 작업을 공유하며 성공 뒤 반복 호출은 no-op인 unit 2개 통과. 수정 전 backend close 호출이 1회에 고정되던 것을 재현 확인 |
| repository startup 초기화 계약 | orphan import artifact를 정리한 뒤에만 사용 가능한 repository를 반환하고, recovery 실패와 backend close 실패 2회를 함께 주입해도 정리를 무한 반복하지 않으며 최초 `startup_recovery_failed`를 보존하는 repository unit 2개 통과. 수정 전 `metadata_close_failed`가 원인 오류를 가리던 경로 확인 |
| repository provider dispose 계약 | factory 완료 전 container dispose 뒤 late repository close 1회와 app-owned cancellation, 생성 완료 뒤 backend close 실패 2회의 bounded retry·unhandled async error 비발생을 provider unit 2개로 검증. 수정 전 late repository `closeCalls=0`, 첫 `metadata_close_failed` 비동기 누출을 재현 확인 |
| 중단 import artifact 복구 계약 | file adapter가 safe-ID `.md`/`.md.part` 일반 파일만 결정적으로 열거하고 예상 밖 파일·디렉터리·link를 제외하는 unit 1개, repository가 metadata가 있는 완성본을 유지하면서 orphan 완성본·임시 파일을 staging 정리하는 unit 1개 통과 |
| 손상 document metadata 보호 계약 | 실제 SQLite document row의 invalid ID, 빈/경로 포함 표시명, traversal/ID 불일치 경로, 잘못된 hash, 음수 크기, 비정수·범위 밖 timestamp, 비-UTF-8 encoding 10종이 `database_corrupt_document`로 실패하고 row를 보존하는 DB unit 1개, 시작 복구가 대응 내부 파일을 삭제하지 않는 repository unit 1개 통과 |
| DB write invariant 계약 | traversal ID, 경로 포함 표시명, ID 불일치 local path, 비-SHA-256 hash, 비-UTF-8 encoding Document 5종이 `database_invalid_document`로 mutation 0건, storage ID가 아닌 progress가 `database_invalid_progress`로 row 0건인 실제 SQLite unit 2개 통과 |
| 중복 import 복사본 복구 계약 | 같은 hash metadata의 내부 복사본을 삭제한 뒤 재입력하면 기존 ID·metadata를 재사용하면서 atomic restore가 파일을 만들고 열 수 있다. 같은 길이의 hash 변조 복사본도 같은 restore가 교체하며 기존 progress를 유지한다. 누락·손상 restore 실패를 각각 주입하면 `file_restore_failed`를 반환하고 기존 destination 상태·최근 열람 시각·metadata·progress를 보존하는 repository unit 4개가 통과했다. file adapter unit 3개로 동일 restore의 누락 생성·기존 교체와 rename 실패 시 기존 파일 보존·임시 파일 정리를 확인했고 symbolic-link restore도 거부한다. 별도 existence query를 interface에서 제거했으므로 repository는 `exists → mutation` 분기를 만들 수 없다. 수정 전 누락 재입력 직후 `PathNotFoundException`과 손상 재입력의 거짓 성공을 재현했고, create/replace 선택 사이 상태 변경 가능성은 단일 연산 계약으로 구조적으로 제거 |
| 중복 복구 recency 부분 성공 계약 | 손상 copy의 atomic restore 성공 뒤 `database_write_failed`를 주입해 repaired file, 기존 last-opened metadata와 progress 전 필드를 보존하고 오류를 반환한다. 같은 source 재시도는 restore 호출 누계 1회, recency write 2회로 정상화되며 기존 ID와 document row 한 건·progress를 유지하는 repository unit 1개 통과 |
| 중복 복구 재개방·시각 정밀도 계약 | 같은 부분 성공 직후 SQLite/repository를 닫고 production startup recovery로 재개방해 repaired file·기존 metadata/progress 보존, restore 누계 1회와 recency write 1회인 후속 성공을 repository unit 1개로 검증했다. 수정 전 기본 clock의 microsecond가 반환 document에만 남아 재조회 row와 달랐고, UTC millisecond 정규화 뒤 정확히 일치함을 확인 |
| document timestamp 집중 계약 | microsecond clock을 최초 import·중복 import·open에 주입해 반환 `importedAt`/`lastOpenedAt`의 UTC millisecond 정규화와 각 SQLite 재조회 값의 정확한 동등성을 repository unit 1개로 검증 |
| 내부 복사본 read-time 무결성 계약 | 누락 파일과 크기 변경·동일 길이 hash 변경·NUL 주입 3종을 `corrupt_document_copy`로 거부하고 metadata·progress·손상 파일·최근 열람 시각을 보존한다. 크기 변경은 byte read 전에 거부되고 hash/NUL 검증만 본문을 읽는 것을 fake store call count로 확인했다. 5 MiB 초과 변조본도 본문 read 0회로 거부하며 파일과 최근 열람 시각을 보존하는 repository unit 1개, 삭제 후 원본 재가져오기 안내 unit 1개가 통과했다. 수정 전 변경 본문이 정상 open되거나 oversized 본문을 먼저 메모리에 읽던 경로 확인 |
| 내부 복사본 bounded read 계약 | file adapter가 요청 limit을 넘는 파일을 초과 감지용 1 byte에서 `file_read_limit_exceeded`로 중단하는 unit 1개, 길이 조회 직후 파일을 1 byte 늘리는 경합에서도 repository가 `corrupt_document_copy`로 정규화하고 metadata·progress·최근 열람 시각을 보존하는 unit 1개 통과. 수정 전 stat 뒤 커진 전체 파일이 unbounded `readAsBytes`에 도달하던 경로 확인 |
| 문서 열기 side-effect ordering 계약 | 실제 SQLite delegate의 progress read 실패를 주입해 `updateLastOpenedAt` 0회, 내부 파일·metadata·progress·최근 열람 시각 보존을 repository unit 1개로 검증. 수정 전 실패한 open이 recency를 먼저 갱신하던 경로 확인 |
| atomic 임시 파일 이중 실패 계약 | write/restore move 실패와 temporary cleanup 실패를 함께 주입해 최초 app-owned/fallback 오류와 기존 destination 보존, 완전한 `.part` 잔류를 file adapter unit 2개로 검증했다. 실제 SQLite를 닫고 재개방한 production startup recovery가 metadata 없는 safe-ID `.part`를 정리하는 repository unit 1개 통과. 수정 전 cleanup `FileSystemException`이 원인 오류를 가리던 경로 확인 |
| 2026-07-18 진행 문서 계약 | 단일-launch suite 최종본에서 Markdown 18개 링크·code fence·heading anchor, P0 요구사항 20개 추적성, Git 추적 경로 229개 중 text 188개의 민감정보·production logging 검사를 재실행해 통과 |
| P0 요구사항 추적성 계약 | FR 12개·NFR 8개의 digest, ID 누락·중복·순서, 자동/수동 근거와 repository-local 경로 검사 통과 |
| Markdown 문서 무결성 계약 | fixture를 제외한 Git Markdown 18개의 code fence·local link·heading anchor 통과. 임시 probe의 unclosed fence, missing file, missing anchor를 각각 의도대로 거부한 뒤 probe 제거 |
| 민감정보·logging 계약 | 229개 Git 추적 경로 중 188개 text 파일에서 금지 signing/credential 이름과 private-key 본문 없음, production log는 metadata-only 1곳 allowlist 통과 |
| 오프라인 저장 voice 계약 | network-required와 locale 불일치 저장 voice의 session 폴백, preference 1회 삭제와 안내, 설정 UI의 online voice 비활성화 통과 |
| Flutter 접근성 계약 | 빈/채워진 목록, reader light/dark, 설정, 개인정보 화면의 label·48dp Android/44pt iOS tap target·text contrast와 200% 글자 전체 흐름 7개 통과 |
| large-document compiler 기준값 | Dart 3.12.2에서 1 MiB 10,697 segments/584ms/최대 event-loop 지연 4.5ms, 5 MiB 53,497 segments/2.62s/10.6ms; 5초/250ms 예산 통과 |
| Android cold-start 측정 계약 | 기본 5회 median 2,000ms·worst 2,200ms fake 집계, 목표 초과의 가시적 성공 보고, Emulator 근거 축소와 offline·미부팅·미설치·debug·버전 누락·잘못된 activity·비정상 timing·ADB 누락 거부 통과. 실제 AVD의 미설치와 debug APK도 각각 명시적으로 거부했으며 실제 RC 수치는 미측정 |
| import/relaunch 통합 — Android | Android 15/API 35 Google APIs arm64 AVD에서 import, production preferences에 코드 원문 읽기 저장, 첫 구간 진행 저장, 앱 트리 폐기·DB 재개방, 설정·두 번째 코드 구간 복원과 발화·완료, 내부 복사 삭제·외부 원본 보존·기존 설정 원복 1개 통과 |
| import/relaunch 통합 — iOS | iPhone 17 Pro Simulator, iOS 26.5에서 같은 흐름 1개 통과 |
| iOS Simulator timeout 복구 계약 | fake Flutter/xcrun으로 정상 성공, 일반 실패, 자식 자체 `124`, runner timeout 후 1회 성공, 두 번 timeout, erase 실패, 120초 전체 복구 예산 소진, `TERM`의 자식 process-group 전달, unsafe 입력 거부를 검증했다. 실제 iPhone 17 Pro Simulator/iOS 26.5에서 Xcode build 뒤 debug connection 무응답을 재현해 480초에 자식 그룹 종료, shutdown/erase/boot 74초, 두 번째 Xcode build 16.8초와 통합 테스트 6초 통과, 최종 Simulator shutdown을 확인했다. |
| iOS 단일-launch CI suite | `ios_ci_suite_test.dart`가 import/relaunch flow를 먼저, 합성 screenshot 상태 flow를 다음에 같은 app launch로 등록하는 정적 계약을 통과했다. 실제 iPhone 17 Pro Simulator/iOS 26.5에서 Xcode build 15.3초 뒤 import와 screenshot 2개 테스트가 총 11초에 통과했고 Simulator shutdown을 확인했다. |
| `flutter test integration_test/store_screenshot_test.dart -d <simulator>` | iPhone 17 Pro Simulator, iOS 26.5에서 5개 화면을 포함한 1개 통과 |
| opt-in platform TTS smoke — iOS | iPhone 17 Pro Simulator, iOS 26.5에서 비네트워크 영어 stop과 한국어·영어 완료 callback 2개 통과. 가청 출력과 실제 기기 통과를 의미하지 않음 |
| opt-in platform TTS smoke — Android | Android 15/API 35 Google APIs arm64 AVD에서 비네트워크 영어 stop 1개 통과, 영어 완료 뒤 한국어는 1회 재시도까지 `speech_service_unavailable`로 실패. Google TTS logcat의 두 `ERROR_SERVICE(-4)`가 app-owned code로 정규화됨을 확인하고 실제 Android 기기 검증으로 이관 |
| `flutter build appbundle --debug` | `app-debug.aab` 생성 성공 |
| `flutter build ios --simulator --debug` | Android 빌드 종료 뒤 단독 실행해 `Runner.app` 생성 성공. 두 Flutter build 동시 실행은 shared ephemeral package 정리 경합을 일으켜 최종 검증에서는 직렬화 |
| GitHub Actions workflow 구문 | Ruby YAML parser로 workflow 3개·job 9개 parse 통과. 현재 shell에는 `actionlint`가 없지만 GitHub가 단일-launch workflow를 parse하고 전체 실행했다. |
| GitHub-hosted CI | `work@b7aac49`의 [실행 29624927859](https://github.com/dldnfl1357/markspeak/actions/runs/29624927859)은 세 job 모두 통과했다. `work@7958636`의 `29625507392`는 iOS 첫 launch가 두 번 멈춰 30분 취소됐다. bounded runner를 반영한 `work@9cf5790`의 `29627545886`은 첫 launch 통과 뒤 두 번째 launch가 반복 timeout되어 21분 41초에 `124`로 실패했다. 단일-launch `work@faab0b7`의 [실행 29628525473](https://github.com/dldnfl1357/markspeak/actions/runs/29628525473)은 Release configuration 40초, Quality and Android builds 4분 49초, iOS Simulator build 10분 52초로 모두 통과했다. iOS suite step은 첫 시도에 Xcode build 107.9초와 두 테스트를 포함해 4분 10초에 통과했다. |
| release 입력 계약 | stable SemVer, build 번호, rollout, 명시 확인 성공/실패 경우 통과 |
| Fastlane 설정 | Fastlane 2.237.0 lane parse와 credential/artifact fail-closed 테스트 통과 |
| release signing 누락 경로 | wrapper가 없는 detached worktree와 GitHub fresh checkout에서 Flutter release 진입점이 의도한 signing 오류로 차단됨을 확인했다. fake 계약은 예상 오류만 성공으로 인정하고 무관 오류와 서명 없는 거짓 성공을 실패시킨다. |
| release signing 정상 경로 | 일회용 JKS로 52,182,168-byte release AAB 생성 및 `jarsigner` 무결성 검증 성공 |
| release artifact 크기 | 52,133,909-byte 비교 기준선 대비 +48,259 bytes, 5 MiB 증가 예산 통과 |
| Android release privacy | merged manifest의 고정 package, 앱 전용 signature permission 1개, network security config/cleartext 없음 확인 |
| iOS app privacy | Simulator `Runner.app`의 Flutter/file selector/shared preferences/SQLite manifest 4개가 tracking·수집·tracking domain 없음을 확인 |
| app icon 자산 계약 | 생성기 실행·type-check, iOS RGB 15개, Android square/round 10개, round 투명 모서리, App Store master 동일성, adaptive/monochrome 연결과 66dp safe-zone transform 통과 |
| Google Play listing icon | 512×512, 8-bit RGBA, sRGB, 16,429 bytes, alpha 채널 유지·전 픽셀 불투명·full-square 모서리·1024KB 상한 계약과 원본 해상도 육안 검토 통과 |
| Google Play feature graphic | 결정적 재생성 SHA-256 동일, 1024×500, 8-bit RGB, sRGB, alpha 없음, 39,938 bytes, 중앙 128...896 × 64...436 safe-area 계약과 원본 해상도 육안 검토 통과 |
| iOS launcher icon | iPhone 17 Pro Simulator Home Screen에서 system mask, label, 소형 가독성 확인 |
| Android launcher icon | adaptive/legacy resource compile과 debug/release AAB 빌드 통과, 전용 screenshot AVD에서는 launcher surface를 별도 검토하지 않아 실제 기기 검증으로 이관 |
| store metadata 계약 | ko-KR Google/App Store 필드 길이, 외부 원본 보존, foreground 이탈 pause와 background 미보장 고지, draft privacy 값 통과 |
| iOS store screenshot 캡처 | production 앱 구성과 합성 fixture로 5개 생성, 각 1320×2868 opaque sRGB RGB PNG와 SHA-256 확인, 원본 해상도 육안 검토 통과 |
| Android store screenshot 캡처 | Android 15/API 35 Google APIs arm64 Pixel 2 AVD의 실제 Flutter surface에서 5개 생성, 각 1080×1920 opaque sRGB RGB PNG, cold-boot lifecycle과 반복 캡처 SHA-256 동일성, 원본 해상도 육안 검토 통과 |
| store screenshot 계약 | 플랫폼별 정확한 5개 순서, 합성 데이터 정책, alt text, 안전한 상대 경로, 10개 파일 hash·크기·alpha와 fail-closed `ready_for_submission: false` 통과 |
| 정적 페이지 브라우저 QA | Chromium에서 index/privacy/support, 375/768/1280px 반응형, 접근성 구조, 링크와 console error 없음 확인 |
| iOS release 설정 | test team ID로 Apple Distribution, manual signing, 고정 bundle/profile build setting 확인 |
| release 문서/정적 검사 | Markdown 링크·code fence, shell/Ruby/plist 문법, action SHA 고정 통과 |

일회용 JKS와 그 키로 서명한 release AAB는 검증 직후 삭제했다. 실제 Play upload key로 빌드한 결과가 아니므로 스토어 제출 성공을 의미하지 않는다.

## 6. CI, beta와 production 상태

현재 `.github/workflows/ci.yml`은 다음 세 job을 정의한다.

1. Ubuntu 24.04 release configuration
   - Ruby 3.3.12, Fastlane 2.237.0 lockfile
   - release 입력, artifact 예산, Android privacy와 cold-start 측정 도구, app icon, store feature graphic·metadata·screenshot, Markdown 문서 무결성, P0 요구사항 추적성, 민감 파일·production log allowlist와 Fastlane lane/fail-closed 테스트
2. Ubuntu 24.04 app quality
   - Flutter 3.44.6, Java 17
   - lockfile 기반 의존성 설치
   - format, analyze, test coverage와 1 MiB compiler 처리량·event-loop 응답성 예산
   - Android signing fail-closed 검사
   - Android debug AAB 빌드
   - 일회용 JKS로 release AAB를 만든 뒤 keystore 제거, 크기 예산과 merged manifest privacy 검사
3. macOS 15 iOS Simulator
   - Flutter 3.44.6
   - 사용 가능한 iPhone Simulator 자동 부팅
   - 실제 SQLite/file/preferences adapter와 fake TTS를 사용해 import, 앱 트리 폐기·DB 재개방 뒤 설정·진행 복원, 완료와 delete를 잇는 통합 계약과 production 앱 구성·합성 fixture의 store screenshot 상태 계약을 한 app launch에서 순서대로 실행
   - 단일 suite 명령을 600초로 제한하고 timeout일 때만 Simulator를 초기화해 1회 재시도. beta도 같은 entrypoint와 runner 사용
   - iOS Simulator debug 빌드
   - CoreGraphics app icon/feature graphic 생성기와 screenshot 정규화기 type-check·재생성, platform/store asset과 screenshot 계약 검사
   - Debug 도구의 정확한 local-network 문구만 허용하고 embedded privacy manifest 검사

CI workflow 권한은 `contents: read`만 사용하고 checkout credential을 남기지 않는다. 외부 action은 검증한 release commit SHA로 고정했다. Git push 자격 증명에는 `workflow` scope를 별도로 승인했고, 토큰 문자열을 파일이나 로그에 기록하지 않은 채 명령 범위 `GH_TOKEN`으로 push했다. 최초 [실행 29624557143](https://github.com/dldnfl1357/markspeak/actions/runs/29624557143)은 release configuration과 iOS를 통과하고 Android signing 검사에서 fresh checkout에 없는 `app/android/gradlew` 직접 호출을 검출했다. 검사 진입점을 `flutter build appbundle --release --no-pub`로 바꾼 [실행 29624927859](https://github.com/dldnfl1357/markspeak/actions/runs/29624927859)은 세 job을 모두 통과했다. 후속 [실행 29625507392](https://github.com/dldnfl1357/markspeak/actions/runs/29625507392)는 iOS 첫 launch 무응답을 반복했고, bounded runner를 반영한 [실행 29627545886](https://github.com/dldnfl1357/markspeak/actions/runs/29627545886)은 첫 launch는 통과했지만 두 번째 launch가 초기화 전후 멈춘다는 범위를 분리했다. runner는 integration 명령을 독립 process group으로 제한하고 `INT`/`TERM`도 자식 그룹에 전달하며, timeout일 때만 120초 전체 복구 예산으로 ephemeral Simulator를 초기화해 1회 재시도한다. CI와 beta는 VM service 발견이 필요한 app launch를 하나로 줄인 `ios_ci_suite_test.dart`를 600초 제한으로 실행한다.

`release-beta.yml`은 넓은 tag glob을 trigger로 사용하되 script에서 stable SemVer를 엄격히 재검증하고 tag commit이 `main`에 포함됐을 때만 진행한다. 모든 품질 게이트 뒤에 동일한 build 번호로 signed AAB/IPA를 만들고 Play Internal과 TestFlight까지만 업로드한다. Android upload keystore는 build step 종료 시 제거하고 Play service account JSON은 artifact 검증이 끝난 upload step에만 노출한다. signed AAB와 archived iOS app도 upload 전에 privacy 계약을 다시 검사한다.

`promote-production.yml`은 수동 입력의 tag, Android version code, iOS build number, rollout, QA boolean, `PROMOTE <tag>` 문자열을 모두 검증한다. workflow commit과 release tag가 `main`에 포함돼야 하며, GitHub API로 `production` environment의 required reviewer rule을 확인한 뒤 두 store job이 환경 승인을 기다린다. Android는 지정 Internal build 하나만 단계적으로 승격하고, iOS는 지정 TestFlight build를 심사에 제출하되 자동 공개하지 않는다. 현재 원격 조회 결과 `production` environment는 404이므로 실제 승격은 시작할 수 없다.

Android release 빌드는 다음 두 경로를 지원한다.

- 로컬: ignored 파일인 `app/android/key.properties`
- CI: `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`

네 값과 실제 keystore 파일이 모두 확인될 때만 release signing config를 만든다. 하나라도 없으면 release task를 실패시키고 debug key로 폴백하지 않는다.

iOS Release/Profile은 `APPLE_TEAM_ID`, Apple Distribution certificate, `match AppStore com.woori.markspeak` profile을 요구한다. `match`는 readonly이고 `ExportOptions.plist`는 manual `app-store-connect` export를 사용한다. 실제 certificate/profile/API key가 없으므로 signed IPA와 TestFlight upload는 아직 검증하지 않았다.

## 7. 알려진 위험과 경고

| 항목 | 현재 영향 | 다음 조치 |
| --- | --- | --- |
| `flutter_tts` Android Kotlin Gradle Plugin(KGP) 적용 | 현재 빌드는 성공하지만 향후 Flutter에서 오류로 바뀔 수 있음 | plugin의 built-in Kotlin 지원 release 추적, 대체 adapter spike 가능성 유지 |
| `flutter_tts` iOS Swift Package Manager(SPM) 미지원 | CocoaPods 빌드는 성공하지만 향후 Flutter 경고가 오류가 될 수 있음 | plugin release 추적, iOS adapter 대안 검토 |
| 실제 기기 TTS callback 미검증 | iOS Simulator는 stop·한국어·영어 callback을 통과했지만 가청 출력 근거가 아니며, Android AVD는 영어 stop/완료 뒤 한국어 Google TTS `ERROR_SERVICE(-4)`를 `speech_service_unavailable`로 재현함 | opt-in smoke를 Android/iOS 실제 기기에서 실행하고 가청·오프라인 결과와 이벤트 순서 기록 |
| 실제 OS 프로세스 재실행 미검증 | 자동 통합 테스트는 앱 트리 폐기와 SQLite 연결 재개방 뒤 진행 복원을 증명하지만 OS 강제 종료·재실행과 lifecycle 차이를 모두 재현하지 않음 | Android/iOS 실제 기기에서 첫 구간 완료 뒤 프로세스를 종료하고 재실행해 다음 구간 복원 확인 |
| interruption 미검증 | 전화, 알람, Bluetooth, 다른 오디오에서 상태가 어긋날 수 있음 | 릴리스 후보 실제 기기 QA 수행 |
| 큰 문서 실제 기기 memory 미측정 | isolate가 UI 정지는 완화하지만 최대 5 MiB 원문과 53,000여 segment 복사로 저사양 기기 peak memory가 커질 수 있음 | Android/iOS 실제 기기에서 5 MiB import-to-first-speech, peak memory와 종료 여부 기록 |
| 실제 기기 cold-start 미측정 | Android 도구의 `TotalTime`은 Activity 표시까지만 측정하고 문서 목록 준비 완료를 증명하지 않으며 iOS 자동 측정도 없음 | non-debuggable RC를 중급 Android/iOS 실제 기기에 설치해 아이콘부터 문서 목록 준비까지 각각 5회 median·최악값 기록 |
| `production` environment 없음 | required reviewer gate가 없어 production workflow가 의도적으로 실패함 | environment와 reviewer를 계정 소유자가 설정 |
| store signing 미구성 | Internal/TestFlight 설치본을 만들 수 없음 | 계정 소유자가 키, 인증서, profile, API 자격 증명 준비 |
| 공개 정책 URL 미게시 | 예정 URL이 외부에서 200인지 확인할 수 없고 store 제출 불가 | 변경을 `main`에 반영한 뒤 GitHub Pages를 `/docs`로 게시하고 비로그인/모바일 네트워크 확인 |
| Android launcher runtime preview 미검증 | resource compiler와 AAB는 통과했지만 제조사별 mask/themed icon 표시를 보장하지 못함 | Android 실제 기기에서 circle/squircle/themed icon과 소형 가독성 확인 |
| Google Play feature graphic은 후보 상태 | 크기·color·safe-area 계약과 원본 검토는 통과했지만 실제 Console crop에서 아이콘과 함께 보이는 결과는 미확인 | Play Console record 준비 후 여러 listing surface preview를 확인하고 승인 |
| iOS/Android screenshot은 후보 상태 | debug Simulator/Emulator와 합성 fixture 결과라 실제 release binary의 최종 store 제출 자산은 아님 | 실제 RC로 플랫폼별 재캡처하고 두 store preview에서 잘림·문구·순서를 검토한 뒤 명시적으로 승인 |
| store metadata 초안 | developer entity, 실제 binary/SDK, 최종 자산이 확정되지 않음 | `ready_for_submission: false` 유지, 제출 직전 Console 질문과 실제 artifact 재검토 |
| hosted iOS Simulator debug connection flake | 첫 app launch 또는 같은 job의 두 번째 launch가 Xcode build 뒤 Flutter unified-log/VM service 발견 전에 간헐적으로 멈췄고, 단일-launch 최종 CI는 통과함 | import와 screenshot 계약을 한 app launch로 유지하고 timeout-only 초기화·1회 재시도로 자원 소진을 제한한다. 일반 실패나 반복 timeout은 숨기지 않은 채 후속 원격 실행 기록을 계속 분리해 관찰 |

완전한 백그라운드 재생은 MVP 보장 범위가 아니다. 실제 기기 검증 전에는 스토어 설명에 화면 잠금이나 백그라운드 연속 재생을 포함하지 않는다.

## 8. 남은 작업

### 저장소에서 이어서 개발할 작업

1. Google Play Console에서 feature graphic의 실제 crop과 listing icon 병치를 검토하고 승인한다.
2. 두 플랫폼 screenshot 후보를 실제 RC로 재캡처해 store preview 검토 후 승인한다.
3. `main` 반영 뒤 GitHub Pages를 게시하고 개인정보처리방침/지원 URL의 외부 HTTP 200을 확인한다.
4. 계정 설정 후 Android Internal과 iOS TestFlight 업로드를 각각 한 번 성공시킨다.
5. 실제 store artifact 크기와 30분 연속 재생 결과를 릴리스 기록에 남긴다.
6. Android/iOS 저사양 실제 기기에서 5 MiB 문서 import-to-first-speech와 peak memory를 기록한다.
7. 중급 Android/iOS 실제 기기에서 cold-start 5회의 문서 목록 준비 median·최악값을 기록한다.

### 계정 소유자가 준비할 작업

- Google Play Console 앱 record, upload key, Play App Signing, 전용 service account
- Apple Developer/App Store Connect 앱 record, distribution certificate, provisioning profile, API key
- private signing repository와 `match` 암호를 사용할지 결정
- GitHub Secrets/Variables와 `production` Environment 승인자 설정
- 실제 Android/iPhone 기기에서 cold-start, TTS, 화면 리더, interruption 테스트
- GitHub Pages `/docs` 게시, developer entity/privacy contact 확정, 최종 스크린샷 검토

서명 키와 `.p8`, `.p12`, service account JSON은 채팅이나 저장소 파일로 전달하지 않는다. GitHub Secrets 또는 계정 소유자가 관리하는 비밀 저장소에 직접 등록한다.

## 9. 다음 실행 순서

1. Google Play feature graphic과 Android/iOS screenshot 후보를 각 store preview에서 확인한다.
2. iOS/Android screenshot 후보를 실제 RC로 재캡처해 승인한다.
3. Android/iOS 실제 기기 cold-start와 TTS 스모크 테스트를 수행한다.
4. 계정 소유자가 GitHub Pages, store credential과 required reviewer가 있는 `production` environment를 설정한다.
5. 실제 기기에서 확인된 TTS callback 차이를 adapter와 테스트에 반영한다.
6. signing 준비가 끝나면 stable tag로 첫 Internal/TestFlight beta를 만든다.
7. 설치본으로 30분 재생, 오프라인, 큰 글자, 화면 리더 QA를 수행한 뒤에만 production 승격을 요청한다.

## 10. 작업 재개 명령

저장소 상태 확인:

```bash
git status --short --branch
git log --oneline --decorate -5
gh run list --limit 10
```

앱 품질 게이트:

```bash
cd app
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test --coverage
dart run tool/benchmark_large_document.dart --sizes-mib=1,5
flutter test integration_test/import_and_play_test.dart -d <android-device-id>
ruby ../scripts/run-ios-simulator-test.rb \
  --timeout-seconds 600 \
  <simulator-udid> \
  integration_test/ios_ci_suite_test.dart
flutter build appbundle --debug
flutter build ios --simulator --debug
```

실제 RC 기기 platform TTS gate:

```bash
flutter test \
  --dart-define=MARKSPEAK_PLATFORM_TTS_SMOKE=true \
  integration_test/platform_tts_smoke_test.dart \
  -d <physical-device-id>
```

서명 재료가 없는 상태의 release 차단 확인:

```bash
cd ..
bash scripts/check-android-release-signing.sh
bash scripts/test-android-release-signing-check.sh
bash scripts/test-release-contract.sh
bash scripts/test-artifact-size.sh
bash scripts/test-android-release-privacy.sh
bash -n scripts/measure-android-cold-start.sh scripts/setup-android-store-emulator.sh scripts/capture-android-store-screenshots.sh scripts/capture-ios-store-screenshots.sh
ruby scripts/test-android-cold-start.rb
ruby scripts/test-ios-simulator-test-runner.rb
ruby scripts/test-app-icon-assets.rb
ruby scripts/test-store-graphics.rb
ruby scripts/test-store-metadata.rb
ruby scripts/test-store-screenshots.rb
ruby scripts/test-documentation.rb
ruby scripts/test-requirement-traceability.rb
ruby scripts/test-sensitive-files.rb
# macOS only
swiftc -typecheck scripts/generate-app-icons.swift
swiftc -typecheck scripts/generate-store-graphics.swift
swiftc -typecheck scripts/normalize-store-screenshots.swift
bash scripts/test-ios-app-privacy.sh
bundle install
bundle exec fastlane lanes
bash scripts/test-fastlane-contract.sh
```

서명된 non-debuggable Android RC의 Activity 표시 진단값 수집:

```bash
ADB_BIN=/absolute/path/to/adb \
  scripts/measure-android-cold-start.sh <physical-device-id>
```

iOS screenshot 후보 재생성:

```bash
bash scripts/capture-ios-store-screenshots.sh
```

Android screenshot 후보 재생성:

```bash
scripts/setup-android-store-emulator.sh
FLUTTER_BIN=/absolute/path/to/flutter scripts/capture-android-store-screenshots.sh
```

## 11. 출시 가능 판정

현재 판정은 **출시 불가, 내부 개발 계속 가능**이다.

- [x] MVP 핵심 기능 구현
- [x] unit/widget 166개, Android 설정·진행 import/relaunch 통합 1개, iOS 기본 통합 2개와 platform callback smoke 2개, analyze, Android debug, iOS Simulator 로컬 통과
- [x] Android release signing fail-closed 로컬 검증
- [x] tag/build/rollout 계약과 Fastlane lane fail-closed 로컬 검증
- [x] Play Internal/TestFlight 및 required-reviewer production workflow 구현
- [x] 앱 내 개인정보 안내, 공개 정책/지원 HTML, ko-KR store 문구 초안과 artifact privacy/크기 게이트 구현
- [x] iOS/App Store, Google Play listing 및 Android legacy·round·adaptive·monochrome 최종 앱 아이콘 적용
- [x] 합성 fixture store screenshot 자동화와 iOS 6.9-inch·Android 1080×1920 후보 각 5개 생성·계약 검증
- [x] Google Play 1024×500 feature graphic 후보 생성·계약·원본 검토
- [x] 1 MiB 이상 Markdown isolate 분리, 동일 결과 테스트와 1/5 MiB 성능 회귀 게이트
- [x] Android release candidate process-cold Activity 표시 측정과 fail-closed 계약
- [x] Markdown 문서 무결성, P0 FR 12개·NFR 8개 자동/수동 근거 연결과 민감 파일·production log CI 계약
- [x] `work` push의 원격 CI 세 job 통과
- [ ] Android/iOS 실제 기기 TTS 통과
- [ ] Android/iOS 실제 기기 cold-start 5회 문서 목록 준비 시간 기록
- [ ] TalkBack/VoiceOver 핵심 흐름 통과
- [ ] 30분 연속 재생과 interruption QA 통과
- [ ] Play Internal/TestFlight 업로드 성공
- [ ] GitHub Pages 게시와 공개 URL 확인
- [ ] 실제 RC store screenshot 준비
- [ ] production 승인과 단계적 출시 설정

## 12. 갱신 규칙

다음 개발 단위를 마칠 때 이 문서의 기준일, Git 스냅샷, 마일스톤 표, 검증 기록, 알려진 위험, 다음 실행 순서를 함께 갱신한다. 로컬 검증과 원격 CI, Simulator와 실제 기기, 임시 키와 실제 store key를 서로 다른 근거로 기록한다.
