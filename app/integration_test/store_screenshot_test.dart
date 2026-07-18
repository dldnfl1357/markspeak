import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:markdown_voice/app/app.dart';
import 'package:markdown_voice/features/documents/domain/document.dart';
import 'package:markdown_voice/features/playback/domain/playback_progress.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';
import 'package:markdown_voice/features/settings/domain/reader_preferences.dart';
import 'package:markdown_voice/providers.dart';

import '../test/support/fake_document_repository.dart';
import '../test/support/fake_reader_dependencies.dart';
import '../test/support/fake_speech_engine.dart';

const _screenshotNames = [
  '01-empty-library',
  '02-document-library',
  '03-markdown-reader',
  '04-reading-settings',
  '05-privacy-and-support',
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerStoreScreenshotIntegrationTest();
}

void registerStoreScreenshotIntegrationTest() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('captures synthetic store screenshot states', (tester) async {
    await tester.pumpWidget(_screenshotApp(FakeDocumentRepository()));
    await tester.pumpAndSettle();
    if (Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
      await tester.pump();
    }

    await _capture(
      binding,
      tester,
      name: _screenshotNames[0],
      expected: find.text('들을 문서를 가져와 보세요'),
    );

    await tester.pumpWidget(
      _screenshotApp(FakeDocumentRepository(documents: _documents)),
    );
    await tester.pumpAndSettle();
    await _capture(
      binding,
      tester,
      name: _screenshotNames[1],
      expected: find.text('MarkSpeak 시작 안내.md'),
    );

    await tester.tap(find.text('MarkSpeak 시작 안내.md'));
    await tester.pumpAndSettle();
    await _capture(
      binding,
      tester,
      name: _screenshotNames[2],
      expected: find.byKey(const Key('markdown-reader')),
    );

    await tester.tap(find.byKey(const Key('reader-settings')));
    await tester.pumpAndSettle();
    await _capture(
      binding,
      tester,
      name: _screenshotNames[3],
      expected: find.byKey(const Key('settings-apply')),
    );

    await tester.tap(find.byTooltip('설정 닫기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('privacy-and-support')));
    await tester.pumpAndSettle();
    await _capture(
      binding,
      tester,
      name: _screenshotNames[4],
      expected: find.text('MarkSpeak 개인정보처리 안내'),
    );
  });
}

Widget _screenshotApp(FakeDocumentRepository repository) {
  return ProviderScope(
    key: ObjectKey(repository),
    overrides: [
      documentRepositoryProvider.overrideWith((ref) async => repository),
      documentPickerProvider.overrideWithValue(QueueDocumentPicker()),
      speechEngineFactoryProvider.overrideWithValue(
        () => FakeSpeechEngine(installedVoices: _voices),
      ),
      readerPreferencesStoreProvider.overrideWithValue(
        MemoryReaderPreferencesStore(_preferences),
      ),
    ],
    child: const MarkdownVoiceApp(),
  );
}

Future<void> _capture(
  IntegrationTestWidgetsFlutterBinding binding,
  WidgetTester tester, {
  required String name,
  required Finder expected,
}) async {
  expect(expected, findsOneWidget);
  await tester.pump(const Duration(milliseconds: 250));
  final bytes = await binding.takeScreenshot(name);
  expect(bytes, isNotEmpty);
}

const _preferences = ReaderPreferences(
  locale: 'ko-KR',
  voiceId: 'ko-offline',
  speechRate: 0.6,
  pitch: 1,
);

const _voices = [
  InstalledVoice(id: 'ko-offline', name: '한국어 오프라인 음성', locale: 'ko-KR'),
  InstalledVoice(
    id: 'en-offline',
    name: 'English Offline Voice',
    locale: 'en-US',
  ),
  InstalledVoice(
    id: 'ko-network',
    name: '한국어 온라인 음성',
    locale: 'ko-KR',
    networkRequired: true,
  ),
];

final _documents = [
  _openedDocument(
    id: 'markspeak-guide',
    displayName: 'MarkSpeak 시작 안내.md',
    markdown: '''
# MarkSpeak으로 문서 듣기

Markdown 문서를 기기 안에 보관하고 내장 음성으로 차분하게 들어보세요.

## 읽기 흐름

- 제목과 문단을 자연스럽게 구분해요.
- 목록과 인용문도 순서대로 읽어요.
- 마지막 재생 위치에서 이어 들을 수 있어요.

> 선택한 원본 파일은 수정하거나 삭제하지 않습니다.
''',
    importedAt: DateTime.utc(2026, 7, 17, 4, 30),
    progress: PlaybackProgress(
      documentId: 'markspeak-guide',
      segmentIndex: 2,
      segmentOffset: 0,
      completed: false,
      updatedAt: DateTime.utc(2026, 7, 17, 5),
    ),
  ),
  _openedDocument(
    id: 'offline-guide',
    displayName: '오프라인 사용 안내.md',
    markdown: '# 오프라인 사용 안내\n\n문서와 재생 위치는 이 기기에 저장됩니다.',
    importedAt: DateTime.utc(2026, 7, 16, 7),
  ),
  _openedDocument(
    id: 'markdown-sample',
    displayName: 'Markdown 듣기 예시.md',
    markdown: '# Markdown 예시\n\n제목, 목록, 링크와 코드 블록을 읽습니다.',
    importedAt: DateTime.utc(2026, 7, 15, 6),
    progress: PlaybackProgress(
      documentId: 'markdown-sample',
      segmentIndex: 1,
      segmentOffset: 0,
      completed: true,
      updatedAt: DateTime.utc(2026, 7, 15, 6, 30),
    ),
  ),
];

OpenedDocument _openedDocument({
  required String id,
  required String displayName,
  required String markdown,
  required DateTime importedAt,
  PlaybackProgress? progress,
}) {
  return OpenedDocument(
    document: Document(
      id: id,
      displayName: displayName,
      localPath: 'documents/$id.md',
      contentHash: 'synthetic-$id',
      sizeBytes: utf8.encode(markdown).length,
      importedAt: importedAt,
      lastOpenedAt: importedAt,
    ),
    markdown: markdown,
    progress: progress,
  );
}
