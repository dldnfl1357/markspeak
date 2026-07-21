# MarkSpeak app

Markdown를 AST로 해석해 발화 세그먼트로 만들고, Android/iOS 내장 TTS로 재생하는 오프라인 우선 Flutter 앱이다. 현재 구현 범위는 TTS 기술 spike, Markdown compiler, 직렬화된 playback state machine, 문서 가져오기와 SQLite 저장소, 문서 라이브러리와 reader UI다.

`PlaybackSession`만 재생 queue와 상태 전이를 소유한다. 엔진 명령과 callback은 하나의 직렬 실행 queue를 통과하며, app-owned utterance ID가 유지되는 callback은 generation으로 이전 세션과 분리한다. 설정·정지 실패 시 `isPrepared`를 해제해 재생과 queue 이동을 막고, 새 `open()`에서 stop과 설정이 모두 성공해야 제어를 복구한다. Flutter lifecycle은 presentation에서 app-owned 이벤트로 바꾸며 앱이 foreground를 벗어나면 현재 발화를 pause하고 복귀 뒤 자동 재생하지 않는다. 다만 `flutter_tts` callback 자체에는 native utterance ID가 없어 stop 뒤 플랫폼의 늦은 callback이 새 발화에 귀속될 가능성은 실제 기기 검증 전까지 남아 있다. `LocalDocumentRepository`가 `PlaybackProgressStore`를 구현하므로 세그먼트 완료 위치는 SQLite에 즉시 저장할 수 있다. 손상된 progress row는 타입과 범위를 검사해 문서 접근을 막지 않고 처음부터 재생으로 폴백하며, 다음 정상 저장으로 덮어쓴다.

`FlutterTtsSpeechEngine`은 plugin의 `0`/`false` 설정·정지 결과를 성공으로 간주하지 않는다. 지원하지 않는 locale이나 사라진 voice는 `voice_unavailable`, 거부된 속도·음높이·볼륨은 `configuration_failed`, 실패한 정지는 `stop_failed`로 정규화한다. Android가 `network_required`를 문자열 `"0"`/`"1"`로 반환하는 형식을 처리하고 `notInstalled` feature가 있는 voice는 `getInstalledVoices()` 결과에서 제외한다. 명시된 voice가 온라인 연결을 요구하거나 정규화한 locale이 설정과 다르면 plugin 상태를 바꾸기 전에 거부한다. Android `TextToSpeech`의 알려진 숫자 오류는 음성 데이터·network·output·service·synthesis·invalid request별 app-owned code로 바꾸고, 알 수 없는 문자열은 `platform_speech_error`로 축소해 UI에 plugin 원문을 노출하지 않는다. 각 code는 사용자가 취할 수 있는 다음 행동을 한국어로 안내한다. `PlaybackSession`도 사용할 수 없는 저장 선택을 locale 기본 음성으로 폴백하며 controller가 해당 voice ID를 로컬 설정에서 지운다. session과 adapter는 플랫폼 정리 실패에도 app-owned stream을 닫는다.

문서는 최대 5 MiB까지 허용하고 `.md`와 `.markdown`만 가져온다. byte stream을 엄격한 UTF-8로 해석하고 NUL을 차단한 뒤 SHA-256으로 중복을 판정한다. 앱 내부 파일을 먼저 atomic rename으로 확정하고 metadata transaction이 실패하면 파일을 롤백한다. 삭제가 중단되어 `.trash` 파일이 남으면 다음 저장소 시작 때 SQLite 상태를 기준으로 원복하거나 삭제를 마무리한다. 같은 hash는 기존 문서를 열고, 같은 이름이라도 내용이 다르면 별도 UUID로 보관한다.

Markdown compiler는 UTF-8 크기가 1 MiB 이상이면 AST 파싱, hash, 세그먼트 생성을 별도 Dart isolate에서 실행한다. 작은 문서는 isolate 시작 비용 없이 호출 isolate에서 처리하며 두 경로는 같은 순수 컴파일 함수와 결정적 결과를 공유한다. `dart run tool/benchmark_large_document.dart --sizes-mib=1,5`는 원문이나 파일 정보를 출력하지 않고 크기, 세그먼트 수, 총 컴파일 시간과 최대 이벤트 루프 지연만 기록한다.

Riverpod provider가 저장소·파일 선택기·compiler·TTS factory·설정 저장소를 주입한다. reader 초기화는 이 의존성을 첫 `await` 전에 캡처하고 repository 준비·문서 open·설정 load·compile 뒤 dispose를 확인해 불필요한 다음 작업과 stale provider read를 막는다. 설정 적용의 compile·session open·로컬 저장 `await` 뒤에는 provider와 session identity를 확인해 reader disposal 후 stale state mutation을 막는다. 문서 목록 controller도 진행 중인 import를 공유해 picker 중복 실행을 막고, provider dispose 뒤 state를 쓰지 않으며, load generation으로 느린 초기/이전 결과가 최신 목록을 덮어쓰지 못하게 한다. 문서 목록은 최근 순서, 가져온 시각, 크기와 이어 들을 위치를 보여 준다. reader는 GitHub Flavored Markdown을 표시하지만 링크를 자동 실행하지 않고, 이미지 URI를 로드하지 않은 채 대체 텍스트만 표시한다. 하단 player bar는 현재 세그먼트, 전체 진행률, 재생 상태와 일치하는 버튼 label을 제공한다. 음성/locale, 속도, 음높이, 코드 블록 정책은 versioned JSON 한 key로 기기 로컬 설정에 함께 저장하며, 이전 다중 key는 payload가 없을 때만 읽는다.

reader 본문은 문단마다 읽기 전용 입력 semantics를 만드는 개별 `SelectableText` 대신 정적 Markdown을 하나의 `SelectionArea`로 감싼다. 문서 선택·복사 기능은 유지하면서 화면 리더에는 일반 문서 텍스트로 노출한다. `test/accessibility/accessibility_contract_test.dart`는 빈/채워진 문서 목록, reader light/dark, 설정, 개인정보 화면의 label·Android/iOS tap target·text contrast와 200% 글자 핵심 흐름을 검사한다.

## 의존성 결정

- `flutter_tts`: Android/iOS 내장 TTS 연결에 필요하며 MIT 라이선스다. plugin API는 `FlutterTtsSpeechEngine` 한 곳에 격리한다.
- `markdown`: Dart 팀이 유지하는 BSD-3-Clause AST parser다. Markdown 전체를 정규식으로 제거하지 않기 위해 사용한다.
- `crypto`: Dart 팀의 BSD-3-Clause SHA-256 구현이다. 같은 문서와 AST 위치에서 안정적인 segment ID를 만들기 위해 사용한다.
- `characters`: Dart 팀의 BSD-3-Clause Unicode grapheme 도구다. emoji와 결합 문자를 중간에서 자르지 않기 위해 사용한다.
- `file_selector`: Flutter 팀의 BSD-3-Clause 시스템 파일 선택기다. Android/iOS 파일 형식 필터와 byte stream 접근을 `FileSelectorDocumentPicker`에 격리한다.
- `path_provider`와 `path`: Flutter/Dart 팀의 BSD-3-Clause 경로 도구다. 앱 전용 support directory와 안전한 상대 경로를 사용한다.
- `sqflite`: BSD-2-Clause SQLite plugin이다. schema version 2, foreign key cascade, transaction, 최근 문서 정렬과 진행 위치를 담당한다.
- `uuid`: MIT 라이선스의 RFC 4122/9562 구현이며 충돌하지 않는 내부 문서명을 만든다.
- `flutter_riverpod`: MIT 라이선스 상태 관리/DI 도구다. 비동기 loading/error 상태와 테스트 provider override에 사용한다.
- `flutter_markdown_plus`: BSD-3-Clause Markdown renderer다. 링크 callback을 등록하지 않고 image builder를 대체해 reader가 네트워크를 자동 사용하지 않게 한다.
- `shared_preferences`: Flutter 팀의 BSD-3-Clause scalar 설정 저장소다. 음성·속도·코드 정책처럼 재생에 중요하지만 문서 원문이 아닌 값만 보관한다.
- `sqflite_common_ffi`: BSD-2-Clause 개발 의존성으로, 실제 SQLite migration을 Flutter unit test에서 실행한다. 앱 binary에는 포함하지 않는다.
- `integration_test`: Flutter SDK에 포함된 BSD 라이선스 개발 의존성이다. Android Emulator와 iOS Simulator에서 파일 복사·SQLite·production preferences, 앱 트리와 DB 재생성 뒤 설정·진행 복원을 포함한 reader 흐름을 검증하고, 합성 fixture 기반 store screenshot 상태를 재현한다. opt-in 실제 기기 테스트는 실제 TTS adapter의 오프라인 음성 조회, 한국어·영어 완료와 stop callback을 검사한다. 출시 binary 기능이나 네트워크 권한은 추가하지 않는다.

이 의존성들은 앱에 인증, 광고, 분석, 네트워크 전송 기능을 추가하지 않는다.

현재 Flutter 3.44.6의 Android와 iOS Simulator 빌드는 성공한다. iPhone Simulator에서 light/dark 전환과 접근성 큰 글자 레이아웃을 확인했고, 별도 통합 테스트가 외부 원본을 보존한 import, production preferences를 통한 코드 읽기 정책과 진행 저장, 앱 트리 폐기와 SQLite 재개방 뒤 설정·다음 구간 복원, 완료와 앱 내부 삭제까지 검증한다. 이 통합 흐름은 Android Emulator와 iOS Simulator에서 통과했지만 실제 OS 프로세스 종료·재실행을 대신하지 않는다. screenshot 통합 테스트는 production provider 경계를 그대로 두고 fake repository/TTS만 주입해 store 화면 5개를 재현하며 iOS 6.9-inch와 Android 1080×1920 후보를 제공한다. 문서 목록의 정보 버튼은 네트워크 없이 개인정보, OS TTS/file provider/backup 경계, 삭제 의미와 공개 지원 경로를 보여 준다. 앱 아이콘과 iOS launch image는 하나의 결정적 CoreGraphics 소스에서 재생성한다. 불투명 iOS/App Store raster, full-square Google Play RGBA listing 자산, Android legacy·round raster와 adaptive/monochrome layer, 1x/2x/3x iOS launch 자산을 제공한다. Google Play feature graphic은 별도 CoreGraphics 생성기에서 1024×500 opaque RGB로 만든다. PR CI는 같은 Flutter 버전으로 format, analyze, test coverage, Android debug AAB, 일회용 키로 만든 release AAB 크기/permission 회귀, app icon·launch image·store graphic·screenshot 계약, iOS Simulator 통합 테스트와 embedded privacy manifest 검사를 수행한다. Android release signing은 `key.properties` 또는 명시적인 CI 환경변수가 모두 있을 때만 활성화되며, 누락 시 debug key로 폴백하지 않는다. `file_picker` 11.0.2는 이 SDK의 AGP 9 호환 모드에서 Kotlin source가 컴파일되지 않아 채택하지 않았고, Flutter 3.44 built-in Kotlin 지원을 명시한 `file_selector`로 교체했다. `flutter_tts` 4.2.5는 Android에서 자체 Kotlin Gradle Plugin을 적용하고 iOS에서 Swift Package Manager를 지원하지 않는다는 향후 호환성 경고가 남아 있다.

iOS Release/Profile은 store build에서만 `APPLE_TEAM_ID`, Apple Distribution 인증서와 `match AppStore com.woori.markspeak` profile을 요구한다. Simulator Debug build에는 이 설정을 강제하지 않는다. 실제 Apple signing material과 TestFlight upload는 계정 소유자가 readonly match 저장소와 App Store Connect secret을 연결한 뒤 검증한다.

## 실제 Markdown 파일 Simulator 스모크

임의의 Markdown 파일을 base64 compile-time 입력으로 Simulator 내부에 쓰고, production `FileSelectorDocumentPicker` adapter, SQLite repository, 내부 복사, Markdown compiler, 삭제와 외부 원본 보존까지 검증한다. 입력 본문을 특정 제목이나 fixture에 묶지 않으며 빈 Markdown도 가져오기 계약에 포함한다. `MARKSPEAK_PERSIST_IMPORTED_DOCUMENT=true`를 함께 주면 테스트 bundle의 production repository에 문서를 남겨 수동 화면 QA에 사용할 수 있다. 네이티브 document picker의 탭 동작 자체는 수동으로 확인한다.

```bash
MARKSPEAK_EXTERNAL_MARKDOWN_BASE64="$(base64 < /absolute/path/to/document.md | tr -d '\n')"
flutter test --no-pub \
  integration_test/external_markdown_import_test.dart \
  -d <simulator-udid> \
  --dart-define="MARKSPEAK_EXTERNAL_MARKDOWN_BASE64=$MARKSPEAK_EXTERNAL_MARKDOWN_BASE64"
```

## 실제 기기에서 남은 TTS 검증

릴리스 후보 실제 기기에서만 다음 opt-in 스모크를 완료 근거로 사용한다. 테스트는 플랫폼이 광고한 비네트워크 음성을 locale별로 명시 선택하고, fixed utterance의 started/completed 순서, progress 범위, 실패 시 1회만 재시도하는 정책과 stop의 단일 cancelled terminal을 검사한다. callback 성공은 소리가 실제로 들렸다는 증거가 아니므로 가청 확인도 함께 수행한다.

```bash
flutter test \
  --dart-define=MARKSPEAK_PLATFORM_TTS_SMOKE=true \
  integration_test/platform_tts_smoke_test.dart \
  -d <physical-device-id>
```

- [ ] Android에서 한국어/영어 고정 문장 재생과 정지
- [ ] iOS에서 한국어/영어 고정 문장 재생과 정지
- [ ] 두 플랫폼에서 started/progress/completed/cancelled/error callback 순서 기록
- [ ] 설치된 음성 목록 필드와 locale 전환 확인
- [ ] stop 직후 늦게 도착하는 callback과 range progress 지원 여부 확인
- [ ] Bluetooth, 다른 오디오, 전화/알람 interruption 확인
- [ ] 화면 잠금/백그라운드는 MVP 보장 범위가 아님을 재확인

콜백 로그에는 event 종류, 임의 utterance ID, offset만 기록하며 발화 텍스트나 파일 정보를 기록하지 않는다.
