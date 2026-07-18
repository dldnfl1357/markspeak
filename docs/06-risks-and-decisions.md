# 06. 리스크 및 의사결정 기록

## ADR-001. Flutter 단일 코드베이스

상태: 채택

결정:

- Flutter로 Android/iOS UI, Markdown 처리, 상태 관리를 공유한다.
- TTS와 백그라운드처럼 OS 차이가 큰 기능은 platform adapter 뒤로 격리한다.

이유:

- 두 native 앱보다 초기 개발/QA 범위가 작다.
- Markdown compiler와 상태 머신을 순수 Dart로 재사용할 수 있다.

재검토 조건:

- TTS/background 구현의 native 코드 비율이 지속적으로 커져 Flutter bridge가 더 복잡해질 때
- iOS/Android UX가 완전히 다른 제품으로 갈라질 때

## ADR-002. 온디바이스 TTS 우선

상태: 채택

결정:

- 첫 출시에서 외부 TTS API를 사용하지 않는다.

장점:

- 서버, API 비용, 계정, 사용량 제한이 없다.
- 문서가 외부로 전송되지 않는다.
- 오프라인 사용이 가능하다.

단점:

- 기기/OS/설치 음성에 따라 품질이 다르다.
- 세밀한 발음 제어와 음성 일관성이 낮다.

검증 정책:

- 플랫폼이 voice를 목록에 제공하거나 언어가 설치됐다고 보고하는 것만으로 재생 가능 판정을 하지 않는다. 릴리스 후보 실제 기기에서 한국어·영어 고정 문장의 완료 callback과 가청 출력을 함께 확인한다.
- Android voice metadata의 문자열 boolean을 정규화하고 `notInstalled` 항목을 제외한다. 저장 voice가 network 연결을 요구하거나 현재 locale과 다르면 선택을 지우고 locale 기본 음성으로 폴백한다. 비네트워크 음성을 명시 선택한 opt-in 스모크가 실패하면 온라인 음성이나 cloud fallback으로 숨기지 않고 릴리스를 차단한다.
- Simulator/Emulator 결과는 adapter 회귀와 환경 문제 재현 근거로만 사용하며 실제 기기 완료 조건을 대체하지 않는다.

재검토 조건:

- 사용자가 고품질 음성에 실제로 지불 의사를 보일 때
- 클라우드 처리에 대한 개인정보/비용/실패 폴백 설계가 준비됐을 때

## ADR-003. Markdown AST 기반 발화

상태: 채택

결정:

- regex로 기호를 제거하지 않고 AST를 의미 세그먼트로 변환한다.

이유:

- 중첩 목록, 링크, code fence, table, HTML을 일관되게 처리하기 위해서다.
- 향후 현재 읽는 부분 하이라이트와 목차 이동에 source range를 재사용할 수 있다.

## ADR-004. 원본 참조 대신 앱 내부 복사

상태: 채택

결정:

- 사용자가 고른 파일을 앱 전용 저장소로 복사한다.
- 시작 시 앱이 생성할 수 있는 safe-ID import artifact만 metadata와 대조해 중단된 임시 파일과 orphan 완성본을 정리한다.
- authoritative document metadata가 storage layout 계약을 위반하면 자동 삭제·격리하지 않고 명시적으로 실패해 내부 복사본을 보존한다.
- document/progress write model도 같은 storage layout 계약을 SQLite mutation 전에 검증한다.
- 앱 지원 디렉터리 아래의 읽기·쓰기·삭제·복구 경로에서 symbolic link 구성요소를 거부한다.
- 같은 hash 문서를 다시 가져올 때 내부 복사본을 열기와 같은 무결성 규칙으로 검증한다. 유실 또는 손상됐으면 destination 존재 여부를 선조회하지 않는 한 atomic restore 연산으로 검증된 새 입력을 복원한 뒤에만 중복 성공과 최근 열람 갱신을 완료한다. 같은 디렉터리의 완전한 임시 파일을 rename해 누락 시 생성하고 기존 파일이면 교체하므로 검사 뒤 파일 상태가 바뀌어도 분기하지 않는다. 복원 실패 시 기존 destination 상태와 metadata·progress·최근 열람 시각을 보존한다.
- 복원 성공 뒤 최근 열람 metadata 쓰기만 실패하면 repaired file은 rollback하지 않는다. 기존 metadata·progress·최근 열람 시각과 storage failure를 보존하고, 후속 재시도가 정상 복사본 검증 뒤 restore를 반복하지 않은 채 최근 열람 쓰기를 완료하도록 한다.
- atomic 생성/복원 실패 뒤 임시 파일 정리는 best-effort로 제한한다. 정리 실패는 최초 app-owned 오류와 기존 destination을 보존하고, 남은 관리 대상 `.part`는 startup recovery가 정리한다.
- production repository는 중단 삭제/import 복구 완료 뒤에만 반환하고, startup recovery와 close가 함께 실패하면 close를 한 번 재시도하되 최초 recovery 오류를 보존한다.
- repository provider는 factory 대기 전에 dispose를 관찰하고, 생성과 폐기가 교차하면 하나의 cleanup future로 늦게 생성된 instance를 닫으며 close 실패를 한 번 재시도한다.
- 문서를 열기 전에 내부 복사본의 실제 길이를 조회해 누락·metadata 크기 불일치·5 MiB 상한 초과를 전체 byte read 전에 거부한다. 실제 read도 metadata 크기에 초과 감지용 1 byte만 더한 범위로 제한해 stat/read 사이 성장 경합을 거부한다. 사전 검사와 bounded read를 통과한 복사본만 NUL·SHA-256·UTF-8을 authoritative metadata와 대조하고, 손상 시 metadata·progress·파일·최근 열람 시각을 유지한 채 명시적으로 실패한다.
- 문서 열기는 본문 무결성과 progress 조회를 모두 성공한 뒤에만 최근 열람 시각을 갱신한다.
- repository가 만드는 document 시각은 SQLite가 보존하는 UTC millisecond 정밀도로 먼저 정규화해 성공 응답과 재조회 row의 값이 달라지지 않게 한다.
- 삭제는 파일 staging 뒤 metadata 제거를 논리적 commit point로 삼고, 이후 물리 정리 실패는 다음 시작에서 재시도한다.

이유:

- document provider/iCloud/원본 이동으로 접근 권한이 사라지는 문제를 피한다.
- 앱의 삭제 의미와 외부 원본 삭제를 분리한다.
- atomic file copy와 metadata insert 사이의 프로세스 종료에도 앱 내부 orphan이 영구 누적되지 않게 한다.
- 손상 metadata를 정상 문서처럼 사용하거나 정상 내부 파일을 orphan으로 오판해 지우는 일을 막는다.
- 손상되거나 비정상적으로 조작된 앱 내부 경로가 외부 파일을 가리켜도 원본을 읽거나 변경하지 않는다.
- metadata만 남고 내부 복사본이 유실되거나 손상된 문서를 사용자가 다시 가져왔을 때 깨진 기존 항목을 성공으로 재사용하지 않고, 이미 검증한 입력을 복구 재료로 사용한다.
- 임시 파일 cleanup이라는 2차 실패가 실제 생성/복원 실패를 가리거나 기존 파일을 손상시키는 일을 막는다.
- cleanup 오류가 실제 startup recovery 원인을 가리거나 부분 초기화된 repository가 UI에 노출되는 일을 막는다.
- 앱 종료 중 provider 생성이 끝나는 경합에서 database handle과 unhandled async close 오류가 남는 일을 막는다.
- 가져오기 뒤 앱 내부 파일이 유실·손상돼도 다른 본문을 정상 문서로 표시하거나 TTS로 읽고 metadata를 정상 접근처럼 갱신하지 않게 한다.
- 비정상적으로 커진 앱 내부 복사본을 무조건 `readAsBytes`로 할당해 5 MiB import 상한을 우회하거나 메모리 압박을 일으키지 않게 한다.
- 길이 조회 뒤 파일이 바뀌는 경합에서도 unbounded allocation이 다시 열리지 않게 한다.
- 복구된 정상 파일을 다시 손상 상태로 rollback하지 않으면서 recency metadata 오류를 숨기지 않고 안전한 재시도로 수렴하게 한다.
- progress backend read가 실패한 요청이 문서 목록의 최근 순서를 바꾸는 부분 성공을 막는다.
- metadata가 이미 사라진 삭제를 오류로 보고해 화면에 유령 문서를 남기지 않으면서, crash와 정리 실패를 같은 durable staging 복구 경로로 처리한다.

비용:

- 저장 공간을 중복 사용한다.
- 원본 변경이 자동 반영되지 않는다.
- 문서를 열 때 file length 조회와 본문 hash 계산 비용이 추가된다.
- 같은 hash를 다시 가져올 때도 기존 내부 복사본의 hash와 UTF-8을 검증하는 I/O 비용이 추가된다.
- bounded stream read는 limit 초과를 판별하기 위해 최대 1 byte를 추가로 읽는다.
- 최근 열람 시각은 progress 조회가 끝난 시점 뒤에 기록되므로 이전 순서보다 미세하게 늦다.
- document 시각의 millisecond 아래 정밀도는 영속 저장 전에 버린다.
- cleanup까지 실패하면 safe-ID `.part`가 다음 repository 시작까지 일시적으로 남을 수 있다.

후속 기능은 “다시 가져오기/새 버전으로 교체”로 제공하고, MVP에서 외부 파일 watch를 구현하지 않는다.

## ADR-005. 완전한 백그라운드 재생은 1.1

상태: 채택

결정:

- MVP는 포그라운드 동작을 보장한다.
- 앱이 `inactive`, background 또는 detached 상태가 되면 현재 발화를 일시정지하고, foreground 복귀 뒤에는 사용자가 직접 재개한다.
- 잠금 화면/백그라운드 연속 재생을 스토어 설명에 넣지 않는다.
- `SpeechEngine` 계약으로 native background engine 교체 지점을 남긴다.

이유:

- plugin TTS가 OS lifecycle, audio focus, process termination에서 일관된 보장을 제공한다고 가정할 수 없다.
- 잘못 구현한 background capability와 foreground service는 심사/배터리/UX 리스크가 크다.

1.1 진입 조건:

- Android foreground service/MediaSession prototype
- iOS background audio prototype
- 화면 잠금 30분, 전화/알람/Bluetooth interruption 테스트
- 스토어 정책과 privacy 검토

## ADR-006. 시스템 파일 선택기는 file_selector

상태: 채택

결정:

- `DocumentPicker` 계약의 Android/iOS 구현으로 Flutter 팀의 `file_selector`를 사용한다.
- Android에는 extension과 MIME type, iOS에는 UTI를 전달하고 가져온 `XFile`은 byte stream으로만 읽는다.

이유:

- Flutter 3.44.6 프로젝트는 AGP 9에서 legacy Kotlin 호환 모드를 사용한다.
- 검토 당시 `file_picker` 11.0.2는 AGP 9만 보고 built-in Kotlin을 가정해 Android Kotlin source를 컴파일하지 않았고, generated registrant가 없는 class를 참조했다.
- `file_selector_android` 0.5.2+7 이상은 Flutter 3.44/Dart 3.12와 built-in Kotlin 지원을 명시하며 같은 시스템 파일 선택 기능을 제공한다.

재검토 조건:

- 파일 선택기에서 공급자별 호환 문제가 실제 기기 검증으로 발견될 때
- 현재 adapter 계약으로 제공할 수 없는 persistent URI 접근이 제품 요구사항이 될 때

## ADR-007. Store 자동화는 잠긴 Fastlane을 사용

상태: 채택

결정:

- Fastlane 2.237.0과 모든 전이 gem을 `Gemfile.lock`의 checksum까지 고정해 CI/release 도구로만 사용한다.
- Android upload와 track 승격은 Linux runner, iOS signing과 TestFlight/App Store 제출은 macOS runner에서 실행한다.
- Fastlane 사용 통계와 update check를 끄고, store credential은 필요한 step에만 주입한다.

이유와 대안:

- Google Play Developer API와 App Store Connect signing/upload 흐름을 각각 직접 구현하면 인증, 재시도, build 선택, 정책 변경 대응을 자체 유지해야 한다.
- 수동 업로드만 사용하면 검증한 build 번호와 실제 승격 대상을 자동으로 묶기 어렵다.
- Fastlane은 Android/iOS store 흐름을 모두 지원하고 MIT license이며, 검토일 기준 유지보수되는 stable release가 있다.

개인정보와 배포 영향:

- Ruby gem은 개발/CI에서만 실행되며 Flutter 앱 artifact나 사용자 기기에 포함되지 않는다.
- 문서 본문, 파일명, 외부 원본 경로를 Fastlane에 전달하지 않는다. 서명된 AAB/IPA, 고정 앱 식별자, release version/build 번호, store가 요구하는 credential만 공식 store API 또는 readonly signing repository로 전송한다.
- 앱 권한, native privacy manifest, 런타임 네트워크 동작은 바뀌지 않는다.

재검토 조건:

- Fastlane 또는 전이 의존성에 해결되지 않은 보안 취약점이나 라이선스 변경이 생길 때
- Store 공식 도구가 같은 fail-closed 계약과 양 플랫폼 자동화를 더 작은 의존성으로 제공할 때
- 잠긴 Ruby/Fastlane 조합이 지원 runner에서 더 이상 실행되지 않을 때

## ADR-008. 1 MiB 이상 Markdown 컴파일은 별도 isolate 사용

상태: 채택

결정:

- 입력의 정확한 UTF-8 크기가 1 MiB 이상이면 AST 파싱, SHA-256과 발화 세그먼트 생성을 `Isolate.run`에서 실행한다.
- 작은 문서는 isolate 시작과 결과 복사 비용 없이 호출 isolate에서 같은 순수 컴파일 함수를 실행한다.
- 1 MiB 합성 입력을 CI에서 측정해 총 컴파일 5초, 최대 이벤트 루프 지연 250ms를 넘으면 실패시킨다. 이 값은 기기 성능 SLA가 아니라 동기 파싱 재유입을 잡는 회귀 한도다.

근거:

- Dart 3.12.2 로컬 기준 기존 구현은 1 MiB를 577ms에 컴파일하는 동안 이벤트 루프를 574ms 막았고, 5 MiB는 2.61초 동안 막았다.
- isolate 적용 뒤 같은 세그먼트 10,697개/53,497개를 만들면서 최대 이벤트 루프 지연은 각각 4.5ms/10.5ms였다. 총 컴파일 시간은 각각 약 590ms/2.62초로 비슷해 응답성을 얻기 위해 처리량을 희생하지 않았다.
- 새 runtime/plugin 의존성을 추가하지 않고 순수 Dart domain 경계를 유지한다.

비용과 재검토 조건:

- 큰 문서 원문과 결과 segment graph를 isolate 사이에서 복사하므로 peak memory가 증가한다.
- 실제 저사양 기기에서 결과 복사 지연이나 메모리 압박이 확인되면 streaming segment protocol 또는 장기 실행 worker isolate를 검토한다.
- 측정값은 개발 머신 기준점이므로 Flutter/Dart/parser 변경 뒤 같은 도구와 실제 기기 import-to-first-speech 측정을 함께 갱신한다.

## ADR-009. TTS 플랫폼 오류는 app-owned code로 축소

상태: 채택

결정:

- `flutter_tts` callback 문자열과 Android `TextToSpeech` 숫자를 UI·상태 머신에 그대로 전달하지 않는다.
- Android의 음성 데이터 미설치, network/timeout, output, service, synthesis와 invalid request를 안정적인 app-owned code로 정규화한다.
- 정확히 알려진 plugin 형식과 숫자만 세분화하고, 나머지는 `platform_speech_error`로 축소한다. 원시 callback 문자열은 사용자 메시지나 로그에 넣지 않는다.
- 상태 머신의 세그먼트당 1회 재시도 정책은 유지하고, 최종 오류에는 다운로드된 음성 선택, 음성 데이터 설치, TTS·오디오 설정 확인처럼 사용자가 취할 수 있는 다음 행동을 제공한다.

이유:

- plugin 오류 문구는 구현 세부사항이고 버전이나 OS별로 달라질 수 있어 앱 계약으로 쓰기 어렵다.
- Android 숫자 상수는 오류 원인과 복구 행동을 구분할 수 있지만 사용자에게 그대로 보여 줄 정보는 아니다.
- 알 수 없는 문자열을 그대로 노출하면 불안정한 UX와 의도하지 않은 native exception 정보 노출이 생긴다.

보류한 대안:

- 오류 callback마다 자동 `stop()`을 추가하지 않는다. 현재 앱은 Android plugin의 별도 audio-focus 요청을 활성화하지 않으며, terminal 오류 뒤 `stop()`이 native service 회복을 보장한다는 실제 기기 근거도 없다. 실제 기기에서 회복 효과가 입증되면 adapter의 명시적인 reset 계약으로 추가한다.

## ADR-010. Reader 설정은 versioned 단일 payload로 저장

상태: 채택

결정:

- locale, voice ID, 속도, 음높이와 code block 정책을 `shared_preferences`의 `reader.preferences.v1` JSON 문자열 하나로 저장한다.
- payload가 없을 때만 기존 다중 key 값을 읽어 이미 설치된 앱의 설정을 유지한다. 다음 설정 저장부터 새 payload를 사용한다.
- payload가 존재하지만 malformed이거나 지원하지 않는 schema version이면 남아 있는 legacy key를 되살리지 않고 안전한 기본값으로 폴백한다.

이유:

- 다섯 key를 순서대로 쓰면 중간 platform write 실패 시 일부 새 값과 일부 이전 값이 섞일 수 있다.
- 단일 `setString`은 앱 adapter가 관찰하는 설정 commit을 한 backend mutation으로 줄이고 voice와 locale처럼 함께 유효해야 하는 값을 같은 version 경계에 둔다.
- legacy key를 payload가 없을 때만 읽어 손상된 최신 설정 대신 오래된 선택이 예고 없이 복원되는 일을 막는다.

한계와 재검토 조건:

- 한 key write는 OS 저장소의 물리적 crash durability까지 보장하는 transaction이 아니다. plugin write 실패는 계속 `settings_save_failed`로 처리한다.
- 설정 규모가 커지거나 부분 업데이트·migration이 복잡해지면 SQLite의 별도 settings table 또는 명시적인 transactional store를 검토한다.
- payload에는 문서 원문, 파일명, 경로나 사용자 식별 정보를 넣지 않는다.

## ADR-011. 식별자가 없는 TTS callback은 제출 순서 slot에 귀속

상태: 채택

결정:

- `flutter_tts` 4.2.5가 Android/iOS native utterance 식별자를 Dart terminal callback에서 제거하므로 callback 도착 당시의 현재 발화 ID를 붙이지 않는다.
- adapter는 plugin에 제출한 발화마다 FIFO callback slot을 만들고, callback은 가장 오래된 slot에 귀속한다.
- `stop()` 성공으로 app-owned `cancelled`를 먼저 보낸 slot도 native terminal callback이 소모할 때까지 terminalized tombstone으로 유지한다. 따라서 다음 발화가 시작된 뒤 이전 `cancelled`/`completed`가 도착해도 이전 slot에서 중복 억제된다.
- plugin이 `speak()`를 거부하거나 호출 자체가 실패해 native callback이 생기지 않은 발화는 slot을 즉시 제거한다.

이유:

- 단일 `_currentUtteranceId`에 callback을 붙이면 stop 직후 새 발화가 시작된 사이 도착한 이전 terminal callback이 새 발화를 취소하거나 완료할 수 있다.
- Android `UtteranceProgressListener`와 iOS `AVSpeechSynthesizerDelegate`는 원래 발화별 식별 정보를 갖지만 현재 plugin의 Dart API가 이를 노출하지 않는다.
- dependency fork 없이 plugin 격리를 유지하면서 이전 callback 소유권을 보존하는 최소 변경이다.

한계와 재검토 조건:

- 이 방식은 native terminal callback이 제출/취소 순서대로 도착한다는 플랫폼 queue 계약에 의존한다. callback 누락·역전은 실제 기기 platform smoke에서 릴리스마다 확인한다.
- plugin이 utterance ID를 Dart callback에 전달하는 API를 제공하면 FIFO 추론을 제거하고 app-owned ID와 직접 대응한다.
- 실제 기기에서 callback 누락이나 역전이 재현되면 식별자를 보존하는 최소 native adapter 또는 검증된 대체 plugin을 검토한다.

## 주요 리스크 표

| 리스크 | 가능성 | 영향 | 대응 |
| --- | --- | --- | --- |
| TTS callback 순서/지원, 오류 문자열과 voice metadata 차이 | 높음 | 높음 | FIFO callback slot/tombstone, app-owned event/code 정규화, 원문 축소, 설치·network flag 필터, opt-in platform smoke, 실제 기기 test |
| 긴 문서에서 UI 정지 | 낮음 | 높음 | 5 MiB 제한, 1 MiB 이상 isolate, 1/5 MiB 성능 fixture와 CI 응답성 예산 |
| Markdown 발화가 부자연스러움 | 높음 | 중간 | AST 규칙과 fixture, 사용자 설정 최소 제공 |
| iOS signing 실패 | 높음 | 중간 | 로컬 1회 성공 후 CI, match readonly, 버전 고정 |
| Play service account 과권한 | 중간 | 높음 | 앱 단위 최소 권한, 결제 권한 금지, key 회전 |
| store 정책 변경 | 중간 | 높음 | 출시 직전 공식 문서/Console 질문 재검토 |
| plugin 유지보수 중단 | 중간 | 높음 | interface 격리, lockfile, 교체 spike 가능 구조 |
| 문서 원문 로그 유출 | 낮음 | 높음 | logging allowlist, 테스트, crash context 검토 |
| 백그라운드 기능 과장 | 중간 | 중간 | 실제 기기 gate 전 스토어 문구 금지 |

## 의존성 채택 체크리스트

패키지를 추가하기 전에 확인한다.

- 최근 stable Flutter에서 빌드되는가?
- Android/iOS 양쪽을 실제로 지원하는가?
- 최근 release/commit/issue 대응 상태는 어떤가?
- 불필요한 네트워크, analytics, 광고 SDK를 끌어오지 않는가?
- license가 앱 배포와 호환되는가?
- native privacy manifest/권한 변경이 필요한가?
- adapter 뒤로 격리할 수 있는가?
- 직접 구현보다 실제로 위험을 줄이는가?

의존성 추가 PR에는 채택 이유와 대안을 한 문단으로 남긴다.
