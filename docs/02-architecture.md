# 02. 코드 아키텍처

## 1. 기술 선택

### 1.1 기본 스택

| 영역 | 선택 | 이유 |
| --- | --- | --- |
| UI/크로스플랫폼 | Flutter stable | Android/iOS UI와 대부분의 로직을 한 코드로 유지 |
| 상태/DI | Riverpod | 테스트에서 provider override가 쉽고 전역 mutable singleton을 피할 수 있음 |
| Markdown AST | `markdown` | 정규식 제거가 아닌 구조 기반 발화 변환 |
| Markdown 화면 | `flutter_markdown_plus` 또는 검증된 동급 패키지 | AST 기반 표시, 링크 정책 제어 |
| TTS | `flutter_tts`를 감싼 adapter | MVP 구현 속도. 앱 코드가 패키지 API에 직접 결합하지 않게 함 |
| 파일 선택 | `file_selector` | Flutter 팀이 유지하며 시스템 문서 선택기와 byte stream 사용 |
| 앱 경로 | `path_provider`, `path` | 외부 원본이 아닌 앱 전용 복사본 관리 |
| 메타데이터 | `sqflite` | 문서/진행 위치를 명시적인 스키마와 migration으로 관리 |
| ID/해시 | `uuid`, `crypto` | 안정적인 문서 식별과 중복 판정 |
| 테스트 | `flutter_test`, `integration_test` | Flutter 공식 테스트 계층 사용 |
| 배포 | GitHub Actions, fastlane | 두 스토어 인증·업로드 절차를 코드화 |

패키지 버전을 이 문서에 고정하지 않는다. 프로젝트 생성 시 Flutter stable과 각 패키지의 현재 stable 호환 버전을 선택하고 `pubspec.lock`을 커밋한다. 의존성 업데이트는 별도 PR에서 테스트와 함께 수행한다.

### 1.2 의도적으로 넣지 않는 것

- 백엔드, 인증, Firebase
- BLoC + Riverpod 같은 중복 상태 관리
- 범용 서비스 로케이터
- 모든 feature에 repository/use case를 기계적으로 만드는 과도한 계층
- JSON 직렬화 코드 생성이 필요 없는 내부 모델에 불필요한 codegen

## 2. 상위 구조

Flutter 공식 가이드의 UI layer와 data layer 분리를 따르되, 실제 변경 단위가 드러나도록 feature-first로 배치한다.

```mermaid
flowchart TD
    UI["View / Widget"] --> VM["ViewModel / Notifier"]
    VM --> UC["Use case: 필요한 곳만"]
    VM --> R["Repository"]
    UC --> R
    R --> FS["File / SQLite services"]
    R --> PARSE["Markdown parser"]
    VM --> SESSION["PlaybackSession"]
    SESSION --> ENGINE["SpeechEngine"]
    ENGINE --> OS["Android TTS / iOS speech"]
```

의존성 방향은 UI에서 platform/data 쪽으로만 향한다. platform 구현이 UI 타입을 참조하면 안 된다.

## 3. 권장 디렉터리

```text
app/lib/
├── main.dart
├── app/
│   ├── app.dart
│   ├── router.dart
│   └── theme.dart
├── core/
│   ├── error/
│   ├── logging/
│   ├── result/
│   └── utils/
├── features/
│   ├── documents/
│   │   ├── domain/
│   │   │   ├── document.dart
│   │   │   └── document_repository.dart
│   │   ├── data/
│   │   │   ├── document_database.dart
│   │   │   ├── document_file_store.dart
│   │   │   ├── file_selector_document_picker.dart
│   │   │   └── local_document_repository.dart
│   │   └── presentation/
│   │       ├── document_list_page.dart
│   │       └── document_list_controller.dart
│   ├── reader/
│   │   ├── domain/
│   │   │   ├── speech_segment.dart
│   │   │   └── markdown_speech_compiler.dart
│   │   ├── application/
│   │   │   └── open_document.dart
│   │   └── presentation/
│   │       ├── reader_page.dart
│   │       └── reader_controller.dart
│   ├── playback/
│   │   ├── domain/
│   │   │   ├── playback_state.dart
│   │   │   ├── speech_engine.dart
│   │   │   └── playback_progress.dart
│   │   ├── application/
│   │   │   └── playback_session.dart
│   │   ├── data/
│   │   │   └── flutter_tts_speech_engine.dart
│   │   └── presentation/
│   │       └── player_bar.dart
│   └── settings/
│       ├── domain/
│       ├── data/
│       └── presentation/
└── providers.dart

app/test/
├── features/
├── fixtures/
├── support/
└── providers_test.dart

app/integration_test/
└── import_and_play_test.dart
```

폴더는 처음부터 전부 만들지 않는다. 기능을 구현하면서 실제 파일이 생길 때 만든다.

## 4. 핵심 컴포넌트 계약

### 4.1 SpeechEngine

TTS 패키지를 직접 호출하는 코드는 adapter 한 곳에만 둔다.

```dart
abstract interface class SpeechEngine {
  Stream<SpeechEngineEvent> get events;

  Future<List<InstalledVoice>> getInstalledVoices();
  Future<SpeechEngineCapabilities> getCapabilities();
  Future<void> configure(VoiceConfiguration configuration);
  Future<void> speak(SpeechUtterance utterance);
  Future<void> stop();
  Future<void> dispose();
}
```

필수 이벤트:

- `started(utteranceId)`
- `progress(utteranceId, start, end)` — 플랫폼이 제공할 때만
- `completed(utteranceId)`
- `cancelled(utteranceId)`
- `failed(utteranceId, code)`

앱의 재생 상태는 plugin callback을 그대로 노출하지 않고 이 이벤트로 정규화한다.

현재 `flutter_tts` 4.2.5는 Android/iOS native callback이 가진 utterance 식별자를 Dart terminal callback에 전달하지 않는다. adapter는 callback 도착 시점의 “현재 발화”를 붙이지 않고, plugin에 제출한 순서의 callback slot을 유지한다. 앱이 `stop()` 성공을 먼저 `cancelled`로 확정해도 해당 slot은 native terminal callback이 도착할 때까지 tombstone으로 남겨, 다음 발화를 시작한 뒤 도착한 이전 `cancelled`/`completed`가 새 utterance를 종료하지 못하게 한다. plugin이 발화 식별자를 전달하게 되면 FIFO 추론 대신 식별자를 직접 검증하는 방식을 우선한다. native callback 순서와 누락 여부는 실제 기기 platform smoke gate로 계속 확인한다.

`getInstalledVoices()`는 plugin 원본 map을 그대로 노출하지 않는다. Android의 `network_required`가 boolean 또는 문자열 `"0"`/`"1"`일 수 있음을 정규화하고, `notInstalled` feature가 있는 항목은 제외한 뒤 안정적인 app-owned voice ID와 locale을 반환한다. 명시된 voice는 network 연결이 필요하지 않고 `_`/`-`와 대소문자를 정규화한 locale이 설정과 같을 때만 사용할 수 있다. adapter는 이 조건을 plugin mutation 전에 확인하고, `PlaybackSession`은 조건을 만족하지 않는 저장 voice를 locale 기본 음성으로 폴백한다. `configure()`는 plugin이 locale 또는 voice 선택을 `0`/`false`로 거부하면 `voice_unavailable`, 속도·음높이·볼륨을 거부하면 `configuration_failed`를 던져야 한다. `stop()`의 `0`/`false` 결과도 `stop_failed`로 처리한다. 설정·정지 실패를 성공이나 늦은 발화 오류로 숨기지 않는다.

Android `TextToSpeech`의 숫자 오류는 adapter 밖으로 그대로 보내지 않는다. 현재 `flutter_tts` 4.2.5가 전달하는 고정 callback 형식을 완전히 일치시킨 경우에만 아래 app-owned code로 바꾸고, 형식이나 숫자가 알려지지 않았으면 `platform_speech_error`로 축소한다. callback 원문은 UI나 로그에 넣지 않는다.

| Android 오류 | 숫자 | app-owned code |
| --- | ---: | --- |
| `ERROR_NOT_INSTALLED_YET` | -9 | `voice_data_missing` |
| `ERROR_NETWORK_TIMEOUT`, `ERROR_NETWORK` | -7, -6 | `speech_network_unavailable` |
| `ERROR_OUTPUT` | -5 | `speech_output_failed` |
| `ERROR_SERVICE` | -4 | `speech_service_unavailable` |
| `ERROR_SYNTHESIS` | -3 | `speech_synthesis_failed` |
| `ERROR_INVALID_REQUEST` | -8 | `speech_request_invalid` |
| 그 밖의 숫자, iOS 또는 알 수 없는 형식 | - | `platform_speech_error` |

엔진 계약에 `resume()`를 강제하지 않는다. 플랫폼별 pause/resume 지원과 callback 의미가 다르기 때문이다. `PlaybackSession.pause()`는 현재 발화를 stop하고 마지막으로 신뢰할 수 있는 offset을 기억한다. `resume()`는 남은 텍스트 또는 현재 세그먼트 처음부터 새 utterance로 다시 요청한다. `SpeechEngineCapabilities`가 range progress를 지원하지 않으면 세그먼트 처음부터 재생하는 것이 명시적인 폴백이다.

### 4.2 MarkdownSpeechCompiler

```dart
abstract interface class MarkdownSpeechCompiler {
  Future<List<SpeechSegment>> compile(
    String markdown,
    SpeechCompilationOptions options,
  );
}
```

`SpeechSegment` 권장 필드:

- `id`: 문서 hash + AST 위치로 만든 안정 식별자
- `kind`: heading, paragraph, listItem, quote, code, tableRow, imageAlt
- `text`: 실제 TTS 입력
- `sourceStart`, `sourceEnd`: 원문 하이라이트 확장용
- `ordinal`: 문서 내 순서
- `pauseAfterMs`: 구조적 쉼 힌트

AST 노드를 먼저 의미 블록으로 변환하고, 너무 긴 블록만 문장 경계로 나눈다. 마침표가 없는 긴 한국어 문장도 안전하게 나눌 수 있도록 최대 문자 수를 둔다. 플랫폼 TTS 제한값에 의존하지 말고 앱의 보수적인 기본값을 사용한다.

`AstMarkdownSpeechCompiler`는 입력의 정확한 UTF-8 크기가 1 MiB 이상이면 AST 파싱, SHA-256과 세그먼트 생성을 `Isolate.run`으로 분리한다. 그보다 작은 문서는 isolate 시작·결과 복사 비용을 피하도록 호출 isolate에서 처리한다. 두 경로는 같은 순수 동기 컴파일 함수를 사용해야 하며 segment ID, 순서, source range와 오류 의미가 달라지면 안 된다. isolate 경계는 plugin/OS 호출을 포함하지 않고 `String`, immutable options와 immutable segment만 전달한다.

### 4.3 PlaybackSession

단일 재생 상태 머신의 소유자다. 화면 widget이 queue index를 직접 바꾸지 않는다.

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> loading: open
    loading --> ready: segments ready
    loading --> error: parse failed
    ready --> playing: play
    playing --> paused: pause
    paused --> playing: resume
    playing --> ready: stop
    playing --> completed: last segment done
    playing --> error: engine failed
    paused --> ready: stop
    completed --> playing: replay
    error --> ready: recover
```

규칙:

- 상태 전이는 한 serial executor/queue 안에서 처리한다.
- `play()`가 연속 호출되어도 동일 세그먼트를 두 번 enqueue하지 않는다.
- 엔진 callback에 session generation 번호를 붙여 이전 세션의 늦은 callback을 무시한다.
- 새 문서를 열 때 기존 엔진을 먼저 stop하고 queue를 교체한다.
- `PlaybackState.isPrepared`는 기존 발화를 성공적으로 stop하고 현재 설정을 적용해 새 발화를 안전하게 시작할 수 있음을 뜻한다. 설정 또는 stop 실패 시 `false`로 내려 재생·이전·다음 제어를 막고, 새 `open()`이 stop과 설정을 모두 성공한 뒤에만 다시 `true`로 올린다. 발화 자체나 진행 저장 실패는 이미 terminal callback을 받은 뒤이므로 재시도할 수 있게 `true`를 유지한다.
- 진행 위치는 세그먼트 완료 시 즉시 저장한다. progress callback이 안정적일 때만 세그먼트 내부 offset을 추가 저장한다.
- presentation의 Flutter lifecycle observer는 `inactive`, `hidden`/`paused`, `detached`를 app-owned `PlaybackLifecycle`로 변환해 상태 머신의 직렬 queue에 전달한다. 포그라운드를 벗어나면 현재 발화를 한 번만 pause하고, `resumed`에서는 사용자의 명시적 입력 없이 자동 재생하지 않는다.
- session과 adapter의 dispose는 플랫폼 stop/cleanup이 실패해도 app-owned event/state stream을 반드시 닫는다.

## 5. 데이터 흐름

### 5.1 파일 가져오기

```mermaid
sequenceDiagram
    participant U as User
    participant P as Picker
    participant I as ImportUseCase
    participant F as FileStore
    participant D as SQLite

    U->>P: Markdown 선택
    P-->>I: 읽기 가능한 stream/path
    I->>I: 크기·확장자·UTF-8 검증
    I->>I: SHA-256 계산
    I->>F: 임시 파일에 복사
    F->>F: atomic rename
    I->>D: metadata transaction
    D-->>U: 문서 열기
```

DB 저장이 실패하면 새로 만든 앱 내부 파일을 정리한다. 반대로 파일 복사가 끝나기 전에 DB row를 만들지 않는다.

같은 SHA-256 metadata가 이미 있으면 기존 문서를 재사용하되, 성공을 반환하기 전에 기록된 앱 내부 복사본을 문서 열기와 같은 크기·NUL·SHA-256·UTF-8 규칙으로 검증한다. 내부 복사본이 유실됐거나 손상됐으면 이번에 선택하고 크기·확장자·UTF-8 검증을 마친 입력 bytes를 기존 `localPath`에 복원한다. 복원은 destination `exists`를 선조회하지 않고 같은 디렉터리의 flush 완료 임시 파일을 atomic rename하는 한 연산이다. rename 시점에 destination이 없으면 생성하고 있으면 교체하므로 검증과 mutation 사이 파일 상태가 바뀌어도 같은 멱등 경로를 사용한다. 복원을 마친 뒤에만 최근 열람 시각을 갱신한다. 복원 실패 시 기존 destination 상태와 metadata·progress·최근 열람 시각을 유지하고 storage failure를 반환한다. 복원 성공 뒤 최근 열람 시각 저장만 실패하면 복구된 파일은 durable하게 유지하고 기존 metadata·progress·최근 열람 시각을 보존한 채 오류를 반환한다. 후속 재시도는 복구된 파일을 다시 검증하고 restore를 반복하지 않은 채 최근 열람 갱신만 완료한다. 어느 경우에도 외부 원본은 수정하지 않는다.

프로세스가 atomic rename 전 종료되거나 rename 실패 뒤 임시 파일 정리까지 실패하면 `documents/<id>.md.part`, rename 뒤 metadata insert 전 종료되면 metadata 없는 `documents/<id>.md`가 남을 수 있다. atomic 생성/복원의 임시 파일 정리는 best-effort이며, 정리 오류가 최초 app-owned 생성/복원 오류를 가리거나 기존 destination을 변경하면 안 된다. repository 시작 시 앱이 생성할 수 있는 safe ID 패턴의 일반 파일만 열거하고 metadata `localPath` snapshot과 대조한다. metadata가 있는 완성본은 유지하고 임시 파일과 metadata 없는 완성본은 staging 삭제한다. 예상 밖 파일·디렉터리·symbolic link는 이 복구가 수정하지 않으며, 정리 중 다시 중단되면 기존 `.trash` 삭제 복구가 다음 시작에 이어서 처리한다.

production repository 생성은 중단 삭제와 중단 import 복구를 모두 마친 뒤에만 초기화된 instance를 반환한다. startup recovery가 실패하면 repository의 논리적 접근을 닫고 backend close를 최초 시도와 한 번의 재시도로 제한해 정리한다. 정리가 함께 실패해도 사용자가 실제로 대응해야 하는 최초 recovery 오류와 stack trace를 보존하며, 부분 초기화된 repository를 presentation에 노출하지 않는다.

Riverpod repository provider는 factory를 기다리기 전에 dispose callback을 등록한다. factory 완료 전 provider가 폐기되면 나중에 생성된 repository를 반환하지 않고 즉시 닫는다. 생성 결과 할당과 dispose가 교차해도 하나의 cleanup future를 공유해 중복 close를 막고, teardown close 실패는 한 번 재시도한 뒤 관찰자 없는 비동기 오류로 누출하지 않는다. factory provider를 별도로 둬 이 경합을 실제 filesystem/plugin 없이 결정적으로 검증한다.

파일 adapter는 OS가 제공한 앱 지원 디렉터리를 신뢰 경계로 삼는다. bounded read·길이 조회·atomic 생성/복원 임시 파일·삭제 staging/commit/rollback과 복구 목록을 수행하기 전에 상대 경로의 lexical containment를 확인하고, 루트 아래 이미 존재하는 모든 경로 구성요소를 `followLinks: false`로 검사한다. 하위 디렉터리나 파일이 symbolic link면 `unsafe_local_path`로 실패시켜 손상된 앱 저장소가 외부 원본이나 다른 경로를 따라가 읽거나 변경하지 못하게 한다. 새 import 생성은 기존 destination을 거부한다. 중복 import 복원은 destination 존재 여부를 분기 조건으로 사용하지 않고 같은 디렉터리의 flush 완료 임시 파일을 rename해 누락 파일을 생성하거나 기존 일반 파일을 교체한다. file store interface는 별도 existence query를 노출하지 않아 repository가 검사와 mutation을 분리하지 못하게 한다. 본문 읽기는 caller가 지정한 최대 byte에 초과 감지용 1 byte만 더한 stream 범위로 제한하며 unbounded read를 노출하지 않는다.

문서 삭제는 내부 파일을 `.trash`에 먼저 staging하고 SQLite의 document row와 cascade progress를 삭제한다. metadata 삭제 성공이 사용자에게 보이는 논리적 commit point다. 그 전의 metadata 실패는 staged 파일을 원위치로 rollback하고 오류를 반환한다. commit point 뒤 staged 파일의 물리 정리가 실패해도 이미 삭제된 문서를 실패로 되돌리지 않으며, staged 경로 자체를 durable cleanup record로 남겨 다음 repository 시작의 중단 삭제 복구가 정리한다.

presentation의 `DocumentListController`는 파일 선택부터 import와 목록 재조회까지 진행 중인 가져오기 작업 하나를 공유한다. 동시에 들어온 가져오기 요청이 시스템 선택기를 중복 실행하거나 같은 source를 두 번 소비하면 안 된다. 초기 로드, 명시적 새로고침과 mutation 뒤 재조회에는 요청 시점의 단조 증가 generation을 부여하고, 가장 최신인 로드만 notifier state를 갱신한다. 초기 provider build가 더 최신인 로드보다 늦게 끝나면 최신 로드 결과를 따라가야 하며 이전 snapshot으로 되돌리면 안 된다.

controller는 repository와 picker 참조를 첫 `await` 전에 확보한다. picker나 저장소 호출이 이미 시작된 뒤 화면/provider가 dispose될 수 있으므로 완료 뒤 `ref.mounted`를 확인하고, 폐기된 notifier에는 data/error state를 쓰지 않는다. 최신 목록 재조회가 실패하면 loading에 머물지 않고 명시적 error state를 게시한다. 파일·DB 원자성과 명령 직렬화의 소유권은 계속 repository에 있으며 presentation은 이를 중복 구현하지 않는다.

### 5.2 문서 열기와 재생

1. repository가 문서 내용과 저장된 진행 위치를 가져온다.
2. compiler가 AST를 발화 세그먼트로 변환한다.
3. controller가 reader 화면 모델과 playback session을 초기화한다.
4. session이 현재 세그먼트를 engine에 전달한다.
5. engine 완료 이벤트가 오면 다음 세그먼트로 이동하고 progress를 저장한다.

repository는 문서를 열 때 file adapter의 길이 조회로 내부 파일 존재 여부와 실제 byte 길이를 먼저 확인한다. 파일이 없거나 실제 길이가 metadata의 `sizeBytes`와 다르거나 5 MiB 상한을 넘으면 전체 본문 byte를 메모리로 읽기 전에 `corrupt_document_copy`로 fail-closed한다. 사전 검사를 통과한 복사본도 metadata의 `sizeBytes + 1`까지만 stream으로 읽어 길이 조회 직후 파일이 커지는 경합을 탐지하며, limit 초과를 같은 손상 오류로 정규화한다. 그 뒤 NUL 부재, SHA-256 `contentHash`와 strict UTF-8을 검증한다. 본문 검증과 저장 progress 조회까지 모든 read-only 단계를 성공한 뒤에만 최근 열람 시각을 갱신한다. progress backend read가 실패하면 metadata·progress·내부 파일과 최근 문서 순서를 바꾸지 않는다. 손상 실패도 metadata·progress·파일을 자동 삭제하거나 최근 순서를 바꾸지 않는다. UI는 내부 경로나 bytes를 노출하지 않고 목록에서 항목을 삭제한 뒤 사용자가 보유한 원본을 다시 가져오도록 안내한다.

reader controller는 초기 build가 시작될 때 repository future, preferences store, compiler와 engine factory를 첫 `await` 전에 캡처한다. repository 준비, 문서 open, 설정 load와 compile이 각각 끝난 뒤 `ref.mounted`를 확인하고, 폐기됐으면 다음 I/O나 engine/session 생성을 시작하지 않는다. 비동기 경계 뒤 폐기된 `ref`에서 새 provider를 읽으면 안 된다.

session을 만든 뒤 설정 재컴파일, session 재준비 또는 설정 저장을 기다리는 동안에도 화면이 dispose될 수 있다. 각 `await` 경계 뒤 `ref.mounted`와 현재 `PlaybackSession` identity를 함께 확인하고, 폐기됐으면 더 이상 notifier state를 쓰지 않은 채 작업 결과를 취소로 반환한다. 이미 시작된 로컬 저장 호출은 완료될 수 있지만 폐기된 화면이나 교체된 session을 갱신하면 안 된다.

## 6. 저장 및 migration

SQLite 최소 테이블:

```sql
CREATE TABLE documents (
  id TEXT PRIMARY KEY,
  display_name TEXT NOT NULL,
  local_path TEXT NOT NULL UNIQUE,
  content_hash TEXT NOT NULL,
  size_bytes INTEGER NOT NULL,
  imported_at INTEGER NOT NULL,
  last_opened_at INTEGER NOT NULL,
  encoding TEXT NOT NULL DEFAULT 'utf-8'
);

CREATE UNIQUE INDEX documents_content_hash_unique
ON documents(content_hash);

CREATE TABLE playback_progress (
  document_id TEXT PRIMARY KEY REFERENCES documents(id) ON DELETE CASCADE,
  segment_index INTEGER NOT NULL DEFAULT 0,
  segment_offset INTEGER NOT NULL DEFAULT 0,
  completed INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL
);
```

- `PRAGMA foreign_keys = ON`을 연결마다 적용한다.
- `user_version`으로 schema version을 관리한다.
- migration은 단위 테스트하고, 실패 시 DB 파일을 자동 삭제하지 않는다.
- `documents`는 authoritative metadata다. insert 전과 row를 domain model로 만들기 전에 safe document ID, ID와 정확히 대응하는 `documents/<id>.md`, 정규화된 Markdown 표시명, lowercase SHA-256, 음수가 아닌 크기, 변환 가능한 timestamp와 정확한 `utf-8` encoding을 검증한다. 잘못된 write model은 DB mutation 전에 `database_invalid_document`로 거부한다. 손상 row는 숨기거나 자동 삭제하지 않고 `database_corrupt_document`로 전체 읽기와 시작 복구를 중단해 내부 복사본을 보존한다.
- repository가 만드는 `importedAt`과 `lastOpenedAt`은 SQLite INTEGER 저장 정밀도와 같은 UTC millisecond로 먼저 정규화한다. 성공 응답의 document와 즉시 다시 읽은 authoritative row가 같은 시각을 가져야 한다.
- `playback_progress`는 원문이 아닌 재생 편의용 파생 데이터다. 저장 전 safe document ID와 음수가 아닌 index/offset을 검증해 `database_invalid_progress`로 잘못된 mutation을 막는다. row를 domain model로 만들기 전에도 document ID, 정수 타입, 음수가 아닌 index/offset, `completed`의 0/1 값과 timestamp 변환 가능성을 검증한다. 유효하지 않으면 문서 metadata나 내부 파일을 삭제하지 않고 progress만 없는 것으로 취급해 처음부터 재생하며, 다음 정상 progress 저장이 같은 row를 덮어쓴다.
- 설정은 `shared_preferences`의 versioned JSON payload 한 key에 저장해 locale·voice·속도·음높이·code 정책이 한 backend mutation으로 바뀌게 한다. payload가 없을 때만 이전 다중 key를 읽고, payload가 존재하지만 손상됐거나 지원하지 않는 version이면 stale legacy 값을 되살리지 않고 안전한 기본값을 사용한다. 이 계약은 앱 수준 부분 적용을 막지만 platform storage의 물리적 내구성을 별도로 보장하지는 않는다. 문서/진행 위치는 SQLite에 둔다.
- repository와 database는 close 시작 시 논리적으로 닫혀 새 읽기·쓰기를 거부하지만 backend handle 종료 완료 여부는 별도로 관리한다. backend close가 실패하면 닫힌 상태를 다시 열지 않은 채 후속 close로 물리 정리를 재시도할 수 있어야 한다. 동시에 호출된 database close는 하나의 in-flight 종료를 공유하고, 성공 뒤 반복 호출은 no-op이다. startup recovery 실패 정리는 이 재시도 가능 close를 최대 두 번 사용하되 cleanup 오류로 최초 recovery 오류를 가리지 않는다.

## 7. 오류 모델

UI에 exception 문자열을 그대로 보여 주지 않는다.

```dart
sealed class AppFailure {
  const AppFailure();
}

final class UnsupportedFileFailure extends AppFailure {}
final class FileTooLargeFailure extends AppFailure {}
final class InvalidEncodingFailure extends AppFailure {}
final class CorruptDocumentCopyFailure extends AppFailure {}
final class StorageFailure extends AppFailure {}
final class SpeechUnavailableFailure extends AppFailure {}
final class SpeechPlaybackFailure extends AppFailure {}
```

각 failure는 다음을 제공한다.

- 로그용 안정적인 code
- 사용자 메시지 key
- 재시도 가능 여부
- 사용자가 취할 수 있는 다음 행동

TTS failure message는 app-owned code만 입력으로 받는다. 음성 데이터가 없으면 기기 TTS 설정의 오프라인 음성 다운로드, network 오류면 다운로드된 음성 선택, service·output 오류면 기기 TTS·오디오 상태 확인, synthesis·request 오류면 재시도 또는 다른 음성 선택을 안내한다. 알려지지 않은 code도 plugin exception 문자열을 보간하지 않고 일반적인 TTS 점검 메시지로 폴백한다.

로그에는 원문 Markdown과 전체 파일 경로를 넣지 않는다.

## 8. 백그라운드 재생 확장 지점

MVP의 `flutter_tts` adapter가 포그라운드 발화를 담당한다. 완전한 백그라운드를 지원하려면 plugin 동작에 기대지 말고 별도 구현으로 교체한다.

권장 1.1 설계:

- Android: foreground service + TextToSpeech + MediaSession + notification
- iOS: 적절한 AVAudioSession category와 background audio capability를 사용하는 native speech session
- Flutter: platform channel로 공통 `SpeechEngine` 계약 유지
- 실제 기기에서 화면 잠금, 전화/알람 interruption, Bluetooth 연결 변화 테스트

대안은 TTS를 임시 오디오로 합성한 뒤 일반 오디오 플레이어로 재생하는 방식이다. 잠금 화면 제어는 쉬워지지만 저장 공간, 합성 지연, iOS/Android 구현 차이와 음성 데이터 저작권/내보내기 정책을 별도로 검토해야 한다. MVP에서는 채택하지 않는다.

## 9. 아키텍처 경계 테스트

- presentation이 `flutter_tts`, `sqflite`, `file_picker`를 직접 import하지 않는다.
- domain은 Flutter SDK에 의존하지 않는다.
- TTS와 파일 선택기는 fake로 교체 가능해야 한다.
- compiler 입력/출력은 순수 Dart로 테스트 가능해야 한다.
- repository 구현만 database/file API를 안다.

## 10. 참고

- [Flutter 앱 아키텍처 가이드](https://docs.flutter.dev/app-architecture/guide)
- [Flutter 아키텍처 개념](https://docs.flutter.dev/app-architecture/concepts)
- [Flutter 계층별 테스트 사례](https://docs.flutter.dev/app-architecture/case-study/testing)
