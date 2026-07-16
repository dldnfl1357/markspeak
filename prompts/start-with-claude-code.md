# Claude Code 시작 프롬프트

`CLAUDE.md`가 `AGENTS.md`를 가져오므로 별도의 규칙을 복사할 필요가 없다. 아래 내용을 Claude Code 첫 프롬프트로 붙여 넣는다.

```text
CLAUDE.md, AGENTS.md, docs/01~06을 읽고 Markdown Voice 개발을 시작해줘.

이번 세션에서는 docs/05-implementation-plan.md의 Milestone 0과 Milestone 1을 실제로 완료해. 설계 제안에서 멈추지 말고 코드, fixture, 테스트, 검증까지 진행해.

필수 결과:
1. 저장소/Flutter 환경/Git 상태 점검
2. app/이 없을 때만 Flutter Android/iOS 프로젝트를 app/에 생성
3. SpeechEngine 계약, app-owned event, FakeSpeechEngine
4. flutter_tts adapter와 고정 문장 play/stop spike
5. AST 기반 MarkdownSpeechCompiler와 SpeechSegment
6. 제목/문단/중첩 목록/링크/이미지 alt/인용/inline code/code block/table/HTML/front matter 발화 규칙
7. 긴 한국어, Unicode, empty/large case를 포함한 fixture와 unit test
8. format, analyze, test, Android debug AAB build. 가능한 환경이면 iOS build도 수행
9. 실제 기기에서만 확인 가능한 TTS 차이는 별도 체크리스트로 기록

중요 제약:
- 앱은 serverless/offline-first다.
- Firebase, 로그인, analytics, 광고, cloud TTS를 넣지 않는다.
- UI가 flutter_tts를 직접 참조하지 않는다.
- Markdown을 regex stripping만으로 처리하지 않는다.
- 기존 구현이 있으면 재생성하지 말고 이어서 작업한다.
- subagent를 사용하지 않는다.

작업 시작 시 짧은 계획을 보여주고 곧바로 구현해. 각 의미 있는 단계 뒤 테스트를 실행하고 실패를 해결해. 끝에는 변경 내용, 실제 실행한 명령과 결과, 남은 실제 기기 검증을 보고해.
```

다음 Milestone을 이어갈 때:

```text
현재 Git diff와 테스트 상태를 먼저 확인한 다음 docs/05-implementation-plan.md의 다음 미완료 Milestone 하나를 끝까지 구현해. CLAUDE.md/AGENTS.md를 지키고, 완료 조건을 테스트와 실행 결과로 증명해.
```
