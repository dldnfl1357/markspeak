# Repository instructions

## Mission

Build a small, offline-first Flutter app that imports Markdown files and reads them with on-device TTS on Android and iOS.

The source of truth is:

1. `docs/01-requirements.md`
2. `docs/02-architecture.md`
3. `docs/03-development-and-validation.md`
4. `docs/04-release-automation.md`
5. `docs/05-implementation-plan.md`
6. `docs/06-risks-and-decisions.md`

The current implementation snapshot and handoff is `docs/07-development-status.md`. It records point-in-time evidence and does not override the sources of truth above.

If code and docs disagree, stop and surface the conflict. Do not silently change product scope.

## Scope constraints

- Keep the MVP serverless and offline-first.
- Do not add authentication, Firebase, analytics, ads, cloud TTS, payment, or document sync.
- Do not claim guaranteed background or lock-screen playback in the MVP.
- Do not add a dependency until its need, platform support, maintenance, license, and privacy impact are checked.
- Do not expose document text, filenames, full paths, or credentials in logs.
- Never delete or modify the user's external source file. Only manage the app-owned copy.

## Architecture rules

- UI code must not import `flutter_tts`, `sqflite`, `file_selector`, or `file_picker` directly.
- Domain and Markdown compiler code must remain pure Dart where practical.
- Put OS/plugin calls behind interfaces such as `SpeechEngine` and repository/service adapters.
- `PlaybackSession` is the only owner of the playback queue and state transitions.
- Normalize TTS callbacks into app-owned events. Ignore stale callbacks with a session generation identifier.
- Parse Markdown into an AST. Do not implement Markdown-to-speech by regex stripping alone.
- Create feature folders only when implementation files exist; avoid empty architecture scaffolding.
- Prefer small immutable models and explicit failures over dynamic maps and raw exception strings.

## Project layout

- Flutter project: `app/`
- Product and engineering docs: `docs/`
- CI: `.github/workflows/`
- Release automation: `fastlane/` and `Gemfile`

Do not run `flutter create .` at repository root because it can overwrite these guide files. Initialize with `flutter create ... app`.

## Required checks

Run from `app/` after Dart/Flutter changes:

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build appbundle --debug
```

For Markdown-only changes, validate links and code fences at minimum. For plugin or iOS changes, build the affected platform when the environment supports it and report any verification that could not be run.

## Test expectations

- Add or update a test for every behavior change and bug fix.
- Use fake TTS and fake platform services for deterministic tests.
- Keep real-device checks for plugin behavior; unit tests do not prove OS TTS behavior.
- Cover duplicate play, stale callbacks, document switching, stop, failure retry, and completion persistence.
- Use fixtures for headings, lists, links, images, code, tables, HTML/front matter, long Korean text, Unicode, empty, and large documents.
- Test outcomes and invariants, not private implementation details.

## Change protocol

- Inspect existing code, docs, and Git status before editing.
- Work milestone by milestone from `docs/05-implementation-plan.md`.
- Do not stop at planning when the requested milestone can be implemented and tested.
- Keep changes focused. Do not combine broad dependency upgrades with a feature.
- Update docs when behavior, commands, architecture, or release setup changes.
- Preserve user changes and avoid destructive Git commands.
- Do not commit or push unless explicitly asked.
- Do not use subagents unless the user explicitly requests delegation or parallel agents.

## Security and release

- Never commit keystores, service-account JSON, `.p8`, `.p12`, provisioning profiles, API keys, or generated secret files.
- Release signing must fail closed; never fall back to a debug key.
- Tags may deploy to Play Internal and TestFlight only.
- Production release requires an approved GitHub `production` environment or an explicit human store action.
- Use least-privilege store accounts and readonly signing material in CI.

## Definition of done for a task

- Requested behavior is implemented, not only described.
- Relevant automated checks pass.
- Errors and lifecycle races are handled.
- Docs and tests reflect the final behavior.
- Remaining platform-only or manual validation is listed clearly.
