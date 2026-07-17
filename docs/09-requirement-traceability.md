# 09. P0 요구사항 추적성

> 이 문서는 [제품 요구사항](01-requirements.md)의 P0 항목을 자동 검증 또는 수동 릴리스 QA에 연결하는 파생 기록이다. 요구사항의 의미나 완료 조건은 변경하지 않으며, 현재 통과 상태는 [개발 진행 현황](07-development-status.md)에 기록한다.
>
> 요구사항 행이 바뀌면 `ruby scripts/test-requirement-traceability.rb`가 digest 불일치로 실패한다. 새 digest를 기계적으로 바꾸기 전에 각 근거가 변경된 인수 조건을 실제로 검증하는지 다시 확인한다.

<!-- p0-requirements-sha256: 8e739a360c7bb35244705ed6512da9c296c87700cf4ae5d3ed16d701d400e7e7 -->

## 추적성 매트릭스

| ID | 자동 검증 근거 | 수동·출시 검증 근거 |
| --- | --- | --- |
| FR-001 | [file selector 계약](../app/test/features/documents/data/file_selector_document_picker_test.dart), [가져오기 저장소 계약](../app/test/features/documents/data/local_document_repository_test.dart), [import 통합 흐름](../app/integration_test/import_and_play_test.dart) | [파일 공급자 실제 기기 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| FR-002 | [앱 내부 파일 저장 계약](../app/test/features/documents/data/document_file_store_test.dart), [문서 저장소 계약](../app/test/features/documents/data/local_document_repository_test.dart), [import 통합 흐름](../app/integration_test/import_and_play_test.dart) | [외부 원본 보존 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| FR-003 | [최근 정렬·진행 저장소 계약](../app/test/features/documents/data/local_document_repository_test.dart), [문서 목록 widget 계약](../app/test/features/documents/presentation/document_list_page_test.dart) | [실제 문서 목록 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| FR-004 | [reader 렌더링 widget 계약](../app/test/features/reader/presentation/reader_page_test.dart), [결정적 화면 상태 통합 계약](../app/integration_test/store_screenshot_test.dart) | [실제 문서·큰 글자 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| FR-005 | [Markdown AST compiler fixture 계약](../app/test/features/reader/domain/markdown_speech_compiler_test.dart) | [실제 문서 청취 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| FR-006 | [PlaybackSession 상태 머신 계약](../app/test/features/playback/application/playback_session_test.dart), [reader 제어 widget 계약](../app/test/features/reader/presentation/reader_page_test.dart) | [실제 기기 TTS·interruption QA](03-development-and-validation.md#6-fake와-platform-검증) |
| FR-007 | [platform TTS adapter 계약](../app/test/features/playback/data/flutter_tts_speech_engine_test.dart), [설정 widget 계약](../app/test/features/reader/presentation/reader_page_test.dart), [설정 저장 계약](../app/test/features/settings/data/shared_preferences_reader_preferences_store_test.dart) | [한국어·영어 오프라인 음성 QA](03-development-and-validation.md#6-fake와-platform-검증) |
| FR-008 | [진행 DB 계약](../app/test/features/documents/data/document_database_test.dart), [설정 저장 계약](../app/test/features/settings/data/shared_preferences_reader_preferences_store_test.dart), [세그먼트 완료 저장 계약](../app/test/features/playback/application/playback_session_test.dart), [앱 트리·DB·설정 재생성 통합 흐름](../app/integration_test/import_and_play_test.dart) | [프로세스 종료·재실행 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| FR-009 | [code fixture compiler 계약](../app/test/features/reader/domain/markdown_speech_compiler_test.dart), [code 정책 저장·재컴파일 widget 계약](../app/test/features/reader/presentation/reader_page_test.dart) | [실제 code 문서 청취 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| FR-010 | [내부 복사·metadata 삭제 계약](../app/test/features/documents/data/local_document_repository_test.dart), [삭제 통합 흐름](../app/integration_test/import_and_play_test.dart) | [외부 원본 비삭제 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| FR-011 | [TTS 오류 code 계약](../app/test/features/playback/data/flutter_tts_speech_engine_test.dart), [행동 가능한 메시지 계약](../app/test/core/presentation/error_messages_test.dart), [문서 오류 widget 계약](../app/test/features/documents/presentation/document_list_page_test.dart) | [음성 데이터 없음·실패 복구 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| FR-012 | [오프라인 voice 선택 계약](../app/test/features/playback/data/flutter_tts_speech_engine_test.dart), [Android release permission 계약](../scripts/test-android-release-privacy.sh), [privacy/store 고지 계약](../scripts/test-store-metadata.rb) | [비행기 모드 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| NFR-001 | [Android 측정 도구 fail-closed 계약](../scripts/test-android-cold-start.rb) — Activity 표시 기준이며 NFR 통과 근거 아님 | [콜드 스타트 측정 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| NFR-002 | [5 MiB·UTF-8 저장소 계약](../app/test/features/documents/data/local_document_repository_test.dart), [isolate 동일성 계약](../app/test/features/reader/domain/markdown_speech_compiler_test.dart), [1·5 MiB benchmark](../app/tool/benchmark_large_document.dart) | [5 MiB 실제 기기 memory QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| NFR-003 | [중복 재생·stale callback 상태 머신 계약](../app/test/features/playback/application/playback_session_test.dart) | [30분 연속 재생 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| NFR-004 | [Android privacy 계약](../scripts/test-android-release-privacy.sh), [iOS privacy 계약](../scripts/test-ios-app-privacy.sh), [store metadata 계약](../scripts/test-store-metadata.rb) | [release별 Privacy·Data safety 검토](08-store-submission.md#4-privacydata-safety-답변-초안) |
| NFR-005 | [Flutter 접근성 계약](../app/test/accessibility/accessibility_contract_test.dart) | [TalkBack·VoiceOver QA](03-development-and-validation.md#9-접근성-검증) |
| NFR-006 | [Android·iOS CI build 계약](../.github/workflows/ci.yml), [release signing 계약](../scripts/check-android-release-signing.sh) | [최소 OS·실제 RC 설치 QA](03-development-and-validation.md#7-수동-릴리스-테스트-표) |
| NFR-007 | [artifact size 단위 계약](../scripts/test-artifact-size.sh), [Android AAB 예산 계약](../scripts/check-android-artifact-size.sh), [CI release build](../.github/workflows/ci.yml) | [기준선 변경 검토 절차](04-release-automation.md#12-롤백과-장애-대응) |
| NFR-008 | [민감 파일·production log allowlist](../scripts/test-sensitive-files.rb), [release secret 최소 노출 workflow](../.github/workflows/release-beta.yml), [오류 원문 축소 계약](../app/test/features/playback/data/flutter_tts_speech_engine_test.dart) | [secret·서명 키 운영 절차](04-release-automation.md#6-github-secrets와-variables) |

## 운영 규칙

- `docs/01-requirements.md`의 P0 행을 추가·삭제·수정하면 모든 매핑을 검토하고 digest를 갱신한다.
- 자동 근거는 저장소에 존재하는 test, checker, build workflow 또는 결정적 benchmark만 허용한다.
- 자동화로 증명할 수 없는 가청 출력, 실제 화면 리더, 콜드 스타트, 장시간 안정성, 최소 OS와 스토어 설문은 수동 gate로 유지한다.
- 한 근거 파일이 여러 요구사항을 검증할 수 있지만, 파일 존재만으로 통과를 주장하지 않는다. 실행 결과는 `docs/07-development-status.md`에 날짜와 환경을 함께 기록한다.
