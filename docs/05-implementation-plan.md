# 05. 개발 순서와 완료 조건

## 전체 일정 예시

혼자 개발할 때 4주 집중 일정이다. 모바일/TTS 경험이 적으면 1~2주 버퍼를 둔다. 스토어 심사 시간은 개발 일정과 분리한다.

| 주차 | 목표 | 결과물 |
| --- | --- | --- |
| 1주 | 기술 spike와 core | 실제 기기 TTS, compiler, playback state machine |
| 2주 | end-to-end MVP | 파일 가져오기 → 렌더링 → 재생 → 진행 저장 |
| 3주 | 제품 품질 | 문서 목록/삭제, 설정, 오류, 접근성, 장시간 테스트 |
| 4주 | 출시 | signing, CI, Internal/TestFlight, 스토어 자산/정책 |

## Milestone 0. 저장소와 위험 제거

현재 상태: `SpeechEngine`, fake와 `flutter_tts` adapter를 구현했고, opt-in platform 스모크가 오프라인 한국어·영어 voice metadata, 완료 callback, stop 취소 불변식을 검사한다. adapter는 식별자를 제거하는 plugin terminal callback을 제출 순서 slot에 귀속하고 stop으로 앱에서 종료한 slot을 native terminal 도착까지 tombstone으로 유지해, 늦은 이전 `cancelled`/`completed`가 다음 발화를 종료하지 못하게 한다. adapter와 `PlaybackSession`은 network 연결이 필요하거나 현재 locale과 다른 저장 voice를 거부해 locale 기본 음성으로 폴백하고 선택을 지운다. Android TTS 숫자 오류는 app-owned code와 행동 가능한 한국어 메시지로 정규화하고 원시 callback 문자열은 노출하지 않는다. iOS Simulator callback 경로는 통과했지만 가청 출력이나 실제 기기를 증명하지 않는다. Android 15 Google APIs AVD는 영어 완료와 stop은 수행하지만 설치됐다고 광고한 한국어 voice 합성에서 Google TTS `ERROR_SERVICE(-4)`를 반환하며, 앱에서는 `speech_service_unavailable`로 관측된다. 따라서 양 플랫폼 실제 기기 완료 조건은 계속 열어 둔다.

작업:

- 실제 package/bundle ID 결정
- `app/` Flutter 프로젝트 생성
- Android/iOS 기본 앱 실제 기기 실행
- `SpeechEngine`과 fake 작성
- 한국어/영어 TTS spike
- platform TTS 오류 code 정규화와 행동 가능한 오류 UI
- AGENTS.md의 명령이 현재 환경에서 맞는지 갱신

완료 조건:

- Android/iOS에서 고정 문장 재생/정지
- plugin callback 순서를 로그로 확인
- format/analyze/test가 CI와 로컬에서 통과
- package ID가 `com.example`이 아님

## Milestone 1. Markdown compiler

작업:

- AST parser 도입
- 제목, 문단, 목록, 링크, 이미지 alt, 인용, code, table 규칙
- 문장/최대 길이 chunking
- `SpeechSegment` source range와 안정 ID
- fixture 기반 unit test
- UTF-8 1 MiB 이상 AST 컴파일의 isolate 분리와 1/5 MiB 성능 회귀 측정

완료 조건:

- 10개 이상 fixture 테스트
- Markdown 제어 기호와 전체 URL을 기본적으로 읽지 않음
- 빈/긴/유니코드 문서에서 exception 없음
- 모든 segment가 제한 길이 이내이고 빈 문자열이 아님
- 큰 문서의 isolate/호출 isolate 결과가 같고 1 MiB CI 응답성 예산을 통과

## Milestone 2. Playback state machine

현재 상태: `PlaybackSession`이 모든 queue와 상태 전이를 직렬화하고 generation으로 stale callback을 무시한다. 설정 또는 stop 실패 시 engine 준비 상태를 명시적으로 해제해 재생·이전·다음 명령을 차단하며, 새 `open()`의 stop·설정 성공 뒤에만 제어를 복구한다. Flutter lifecycle은 app-owned 이벤트로 변환하며 foreground 이탈 시 한 번만 pause하고 복귀 뒤 자동 재생하지 않는다. 발화 실패는 1회만 자동 재시도하고 진행 저장 실패는 queue 전진을 막는다. 플랫폼 정리 실패와 실패한 `stop()` 반환값도 단위·widget 테스트로 고정했다.

작업:

- `PlaybackSession`
- play/pause/resume/stop/next/previous
- engine event 정규화
- session generation으로 stale callback 차단
- 세그먼트 완료 시 progress 저장

완료 조건:

- 중복 play와 callback race unit test
- 문서 전환 중 이전 발화가 이어지지 않음
- stop 뒤 자동으로 다음 segment로 넘어가지 않음
- engine failure가 무한 재시도되지 않음

## Milestone 3. 파일과 문서 라이브러리

현재 상태: 앱 내부 atomic copy, SQLite schema version 2와 migration, 중복 hash, 최근 정렬, 진행 복원과 중단된 import/delete 복구를 구현했다. 같은 hash를 다시 가져올 때 기존 내부 복사본을 열기와 같은 무결성 규칙으로 검증하고, 유실 또는 손상됐으면 destination 존재 여부를 선조회하지 않는 단일 atomic restore로 복구한 뒤에만 중복 성공과 최근 열람 갱신을 완료한다. restore는 같은 디렉터리의 flush 완료 임시 파일을 rename해 누락 시 생성하고 기존 파일이면 교체하므로 검사와 mutation 사이 상태 변경에도 같은 멱등 경로를 사용한다. 복원 실패는 기존 destination 상태와 metadata·progress·최근 순서를 보존한다. 복원 성공 뒤 최근 열람 metadata 쓰기만 실패하면 repaired file은 durable하게 유지하되 기존 metadata·progress·최근 순서와 오류를 보존한다. 재시도는 정상화된 복사본을 검증한 뒤 restore를 반복하지 않고 최근 열람 갱신에 수렴한다. atomic 생성/복원 실패 뒤 임시 파일 정리는 best-effort로 수행해 정리 실패가 최초 app-owned 오류를 가리지 않으며, 남은 safe-ID `.part`는 다음 startup recovery가 정리한다. 문서를 열 때는 file adapter로 실제 길이를 먼저 조회해 내부 복사본의 누락·metadata 크기 불일치·5 MiB 상한 초과를 전체 byte read 전에 거부한다. 실제 본문 read도 metadata 크기에 초과 감지용 1 byte만 더한 stream 범위로 제한해 길이 조회 직후 파일이 커지는 경합을 손상으로 거부하고, 통과한 복사본만 NUL·SHA-256·UTF-8을 검증한다. 본문과 progress read를 모두 성공한 뒤에만 최근 열람 시각을 갱신하므로 실패한 open은 metadata·progress·파일·최근 순서를 보존한다. 시작 시 safe ID의 `.md.part`와 metadata 없는 `.md`만 staging 삭제하고 정상 내부 복사본과 예상 밖 entity는 유지한다. production repository는 이 복구가 끝난 뒤에만 반환하며, 복구와 close가 함께 실패하면 정리를 한 번 재시도하되 최초 복구 오류를 보존한다. repository provider도 factory 대기 전에 dispose hook을 등록해 늦게 생성된 instance를 닫고, 하나의 cleanup future로 close 실패를 한 번 재시도한다. document/progress write model은 storage layout과 음수 범위를 mutation 전에 검증한다. authoritative document row는 ID/경로/표시명/hash/크기/timestamp/encoding을 검증하고 손상 시 읽기와 복구를 fail-closed해 row와 내부 파일을 보존한다. repository가 생성하는 document 시각은 SQLite INTEGER 저장과 동일한 UTC millisecond로 정규화해 성공 응답과 재조회 결과를 일치시킨다. 삭제는 metadata 제거를 논리적 commit point로 사용해 이전 실패는 파일을 rollback하고 이후 staged 파일 정리 실패는 다음 시작에서 마무리한다. 파일 adapter는 앱 지원 디렉터리 아래의 symbolic link 구성요소를 모든 읽기·쓰기·삭제·복구 경로에서 거부해 외부 경로를 따라가지 않는다. repository/database close는 시작 뒤 새 작업을 차단하면서 backend 종료 완료를 별도로 추적해 실패한 물리 정리를 재시도하고 동시 database close를 한 작업으로 합친다. 저장된 progress는 domain 변환 전에 ID·타입·음수 범위·completed 값·timestamp를 검증하며, 손상된 파생 row는 문서와 내부 복사본을 유지한 채 처음부터 재생으로 폴백하고 다음 정상 저장으로 복구한다.

작업:

- file picker, UTF-8/크기 검증
- 앱 내부 atomic copy와 hash
- SQLite schema/migration
- 목록, 최근 정렬, open, delete
- 동일 파일 정책

권장 중복 정책:

- 같은 hash가 이미 있으면 “이미 가져온 문서 열기”를 기본 동작으로 한다. 내부 복사본이 유실됐거나 손상됐으면 검증된 재입력으로 atomic 복원한 뒤 기존 문서를 연다.
- 동일 파일명인데 내용이 다르면 별도 UUID/내부 파일명으로 보관한다.

완료 조건:

- 외부 원본 삭제 뒤에도 앱 문서 열림
- 앱에서 삭제해도 외부 원본은 유지
- import 중 실패 시 orphan row/file 없음
- DB migration test 통과

## Milestone 4. Reader UI

현재 상태: 문서 목록과 reader UI를 구현했고, 통합 테스트가 외부 원본을 보존한 import, production preferences adapter를 통한 코드 읽기 정책 저장, fake TTS 진행 저장, 앱 트리 폐기와 SQLite 재개방 뒤 설정·다음 구간 복원, 완료와 앱 내부 복사 삭제까지 검증한다. reader 설정 다섯 값은 versioned JSON 한 key로 저장해 다중 key 부분 적용을 막고, payload가 없을 때 기존 설정을 읽는 호환 경로를 유지한다. reader 초기화는 repository 준비·문서 open·설정 load·compile 각 비동기 경계에서 dispose를 확인해 다음 I/O나 engine 생성을 중단한다. 설정 적용 중에도 현재 session을 확인해 폐기된 notifier state를 쓰지 않고 취소하며 engine을 정리한다. 문서 목록 controller는 동시 import를 한 작업으로 합치고, dispose 뒤 상태 갱신을 중단하며, generation으로 느린 초기/이전 목록 load가 최신 snapshot을 덮어쓰지 못하게 한다. 이 흐름은 Android Emulator와 iOS Simulator에서 통과했으며 실제 OS 프로세스 종료는 릴리스 기기 수동 gate로 유지한다. 빈/채워진 목록, reader light/dark, 설정, 개인정보 화면은 자동 label·tap target·contrast 지침과 200% 글자 전체 흐름을 통과한다. 실제 TTS와 TalkBack/VoiceOver 검증은 남아 있다.

작업:

- 문서 목록과 empty/error/loading 상태
- Markdown reader
- 하단 player bar
- 현재 segment와 전체 진행률 표시
- 음성/속도/code 설정
- dark mode와 semantics

완료 조건:

- 큰 글자에서 핵심 컨트롤 잘림 없음
- 재생 상태와 버튼 label이 일치
- TalkBack/VoiceOver로 주요 흐름 수행 가능
- 문서 재실행 시 마지막 완료 segment 복원

## Milestone 5. 출시 안정화

현재 상태: PR CI, Android upload signing fail-closed, 고정된 fastlane, strict tag 기반 Internal/TestFlight workflow, required-reviewer production 승격 workflow, release AAB 크기 회귀 차단, Android/iOS 생성 artifact privacy 계약, 앱 내 개인정보 안내와 공개 개인정보/지원 HTML, ko-KR store 문구 계약, iOS/App Store·Google Play listing 및 Android adaptive/monochrome 앱 아이콘, 전용 iOS launch image, Google Play feature graphic을 구현했다. 합성 fixture 기반 screenshot 자동화와 iOS 6.9-inch·Android 1080×1920 후보 5장씩도 준비했다. Android release candidate의 process-cold Activity 표시 시간을 반복 측정하는 fail-closed 도구 계약은 마련했지만 문서 목록 준비까지의 실제 기기 5회 측정, 실제 RC screenshot 재캡처·승인은 남아 있다. GitHub Pages 게시, 실제 upload key/스토어 계정 연결과 첫 beta 업로드, 실제 기기 QA도 남아 있다.

작업:

- Android upload signing/Play App Signing
- iOS signing/App Store Connect API key/match
- GitHub Actions PR CI
- tag 기반 Internal/TestFlight
- 개인정보처리방침/지원 페이지
- 아이콘/스크린샷/설명
- 릴리스 QA표 수행

완료 조건:

- tag 하나로 두 beta 채널 업로드
- production environment 승인 없이는 공개 불가
- secret scanning에서 민감 파일 없음
- 실제 기기 30분 테스트 통과
- 스토어 설명과 MVP 기능 일치

## 우선순위 판단 규칙

기능 아이디어가 추가되면 아래 순서로 판단한다.

1. Markdown을 더 자연스럽게 듣는 데 직접 필요한가?
2. 파일과 음성이 외부로 전송되지 않는 기본 모델을 깨는가?
3. Android/iOS 양쪽에서 검증 가능한가?
4. 앱 서버나 운영 인력을 새로 요구하는가?
5. 지금 넣지 않으면 기존 데이터/아키텍처를 깨고 다시 만들어야 하는가?

1번이 아니고 4번이 맞으면 첫 출시에서 제외한다. 미래 확장은 interface와 migration 가능성만 남기고 미리 구현하지 않는다.

## 최종 Definition of Done

- [x] P0 요구사항이 테스트 또는 수동 QA 항목에 연결됨
- [x] Android/iOS release build 성공
- [x] 모든 자동 테스트와 analyze 통과
- [ ] 실제 기기에서 한국어/영어 읽기 성공
- [ ] 30분 연속 재생 안정성 확인
- [ ] 데이터 삭제와 외부 원본 비삭제 확인
- [ ] privacy/Data safety 답변 재검토
- [ ] Internal/TestFlight 설치본으로 최종 QA
- [ ] production 승인/단계적 출시 설정
- [ ] rollback/긴급 수정 절차 확인
