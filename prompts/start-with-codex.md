# Codex 시작 프롬프트

아래 내용을 Codex CLI의 첫 프롬프트로 붙여 넣는다.

```text
이 저장소의 AGENTS.md와 docs/01~06 문서를 모두 읽고 Markdown Voice 개발을 시작해줘.

이번 작업 범위는 docs/05-implementation-plan.md의 Milestone 0과 Milestone 1이다. 계획만 제시하지 말고 실제 코드와 테스트까지 구현해라.

구체적인 목표:
1. 현재 저장소와 개발 환경을 점검한다.
2. app/이 없다면 문서를 보존한 채 Flutter Android/iOS 프로젝트를 app/에 생성한다. 프로젝트명은 markdown_voice다.
3. 패키지/Bundle ID가 아직 확정되지 않았다면 로컬 spike용 임시 ID를 명시하고, 출시 전 변경해야 하는 blocking TODO를 README에 남긴다. 이미 실제 ID가 설정되어 있으면 보존한다.
4. SpeechEngine 인터페이스, 정규화된 이벤트 모델, FakeSpeechEngine을 만든다.
5. flutter_tts adapter와 고정 문장 재생/정지 spike 화면을 만든다. UI가 plugin을 직접 import하지 않게 한다.
6. Markdown AST 기반 MarkdownSpeechCompiler와 SpeechSegment를 만든다.
7. 제목, 문단, 중첩 목록, 링크, 이미지 alt, 인용, 인라인 코드, 코드 블록, 표, HTML, YAML front matter 규칙을 구현한다.
8. 긴 한국어와 Unicode를 포함한 fixture 및 unit test를 작성한다.
9. dart format, flutter analyze, flutter test, Android debug appbundle build를 실행한다. iOS build가 현재 환경에서 가능하면 함께 실행한다.
10. 실제로 실행하지 못한 실제 기기 TTS 검증은 추측으로 통과 처리하지 말고 체크리스트로 남긴다.

제약:
- 서버, Firebase, 인증, analytics, cloud TTS를 추가하지 않는다.
- 정규식만으로 Markdown 전체를 제거하지 않는다.
- 의존성을 최소화하고 추가 이유를 결과에 설명한다.
- 기존 파일이나 사용자 변경을 덮어쓰지 않는다.
- subagent를 사용하지 않는다.

먼저 짧은 실행 계획과 확인한 위험을 알려준 뒤 바로 구현을 진행하고, 테스트 실패가 있으면 원인을 고쳐서 다시 검증해라. 최종 응답에는 변경 파일, 실행한 검증, 실제 기기에서 남은 검증만 간결히 정리해라.
```

Milestone 0/1이 끝난 뒤 다음 세션에서는 다음처럼 진행한다.

```text
AGENTS.md와 docs/05-implementation-plan.md를 기준으로 현재 구현 상태를 확인하고 다음 미완료 Milestone 하나를 구현해줘. 기존 테스트와 문서를 보존하고, 해당 Milestone의 완료 조건을 모두 검증해. 계획만 쓰지 말고 코드와 테스트까지 완료해.
```
