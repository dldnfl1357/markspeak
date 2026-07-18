import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:markdown_voice/app/app.dart';
import 'package:markdown_voice/features/documents/application/import_document.dart';
import 'package:markdown_voice/features/documents/data/document_database.dart';
import 'package:markdown_voice/features/documents/data/document_file_store.dart';
import 'package:markdown_voice/features/documents/data/file_document_import_source.dart';
import 'package:markdown_voice/features/documents/data/local_document_repository.dart';
import 'package:markdown_voice/features/documents/domain/document_import_source.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';
import 'package:markdown_voice/features/reader/domain/speech_segment.dart';
import 'package:markdown_voice/features/settings/data/shared_preferences_reader_preferences_store.dart';
import 'package:markdown_voice/features/settings/domain/reader_preferences.dart';
import 'package:markdown_voice/providers.dart';
import 'package:path/path.dart' as p;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  registerImportAndPlaybackIntegrationTest();
}

void registerImportAndPlaybackIntegrationTest() {
  testWidgets(
    'imports an external file, restores progress and preferences after relaunch, completes playback, and deletes only the internal copy',
    (tester) async {
      final sourceRoot = await Directory.systemTemp.createTemp(
        'markspeak-integration-source-',
      );
      final applicationRoot = await Directory.systemTemp.createTemp(
        'markspeak-integration-app-',
      );
      final sourceFile = File(p.join(sourceRoot.path, 'integration.md'));
      const markdown = '# 통합 테스트\n\n```dart\nfinal answer = 42;\n```';
      await sourceFile.writeAsString(markdown, flush: true);

      var repository = await _openRepository(applicationRoot);
      final preferencesStore = SharedPreferencesReaderPreferencesStore();
      final originalPreferences = await preferencesStore.load();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        try {
          await repository.close();
        } finally {
          try {
            await preferencesStore.save(originalPreferences);
          } finally {
            if (await applicationRoot.exists()) {
              await applicationRoot.delete(recursive: true);
            }
            if (await sourceRoot.exists()) {
              await sourceRoot.delete(recursive: true);
            }
          }
        }
      });
      await preferencesStore.save(ReaderPreferences.defaults);

      final picker = _SingleDocumentPicker(
        FileDocumentImportSource(
          path: sourceFile.path,
          displayName: 'integration.md',
          declaredSizeBytes: await sourceFile.length(),
        ),
      );
      final firstEngine = _FakeSpeechEngine();
      await tester.pumpWidget(
        _testApp(repository: repository, picker: picker, engine: firstEngine),
      );
      await tester.pumpAndSettle();

      expect(find.text('들을 문서를 가져와 보세요'), findsOneWidget);
      await tester.tap(find.byKey(const Key('import-document-empty')));
      await _pumpUntil(
        tester,
        () => find.text('integration.md').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(find.text('integration.md'), findsOneWidget);
      expect(find.text('구간 1 / 2'), findsOneWidget);
      final imported = (await repository.listDocuments()).single;
      final internalCopy = File(
        p.join(applicationRoot.path, imported.localPath),
      );
      expect(await internalCopy.readAsString(), markdown);
      expect(await sourceFile.readAsString(), markdown);

      await tester.tap(find.byKey(const Key('reader-settings')));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('원문 읽기'));
      await tester.tap(find.byKey(const Key('settings-apply')));
      await tester.pumpAndSettle();

      expect(
        (await SharedPreferencesReaderPreferencesStore().load())
            .codeBlockPolicy,
        CodeBlockPolicy.readAloud,
      );
      expect(find.text('final answer = 42;'), findsWidgets);

      await tester.tap(find.byKey(const Key('playback-primary')));
      await _pumpUntil(tester, () => firstEngine.calls.length == 1);
      expect(firstEngine.calls.single.text, '통합 테스트');

      firstEngine.complete(firstEngine.calls.single.id);
      await _pumpUntil(tester, () => firstEngine.calls.length == 2);
      expect(firstEngine.calls.last.text, 'final answer = 42;');
      final savedBeforeRelaunch = await repository.loadProgress(imported.id);
      expect(savedBeforeRelaunch?.segmentIndex, 1);
      expect(savedBeforeRelaunch?.completed, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpUntil(tester, () => firstEngine.isDisposed);
      await repository.close();

      repository = await _openRepository(applicationRoot);
      final relaunchedEngine = _FakeSpeechEngine();
      await tester.pumpWidget(
        _testApp(
          repository: repository,
          picker: _NullDocumentPicker(),
          engine: relaunchedEngine,
        ),
      );
      await _pumpUntil(
        tester,
        () => find.text('integration.md').evaluate().isNotEmpty,
      );

      expect(find.textContaining('2번째 구간부터 이어 듣기'), findsOneWidget);
      await tester.tap(find.text('integration.md'));
      await _pumpUntil(
        tester,
        () => find.text('구간 2 / 2').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('playback-primary')));
      await _pumpUntil(tester, () => relaunchedEngine.calls.length == 1);
      expect(relaunchedEngine.calls.single.text, 'final answer = 42;');

      relaunchedEngine.complete(relaunchedEngine.calls.single.id);
      await _pumpUntil(
        tester,
        () => find.text('처음부터 재생').evaluate().isNotEmpty,
      );
      final completed = await repository.loadProgress(imported.id);
      expect(completed?.segmentIndex, 1);
      expect(completed?.completed, isTrue);

      await tester.tap(find.byType(BackButton));
      await _pumpUntil(
        tester,
        () => find.textContaining('끝까지 재생함').evaluate().isNotEmpty,
      );
      expect((await repository.loadProgress(imported.id))?.completed, isTrue);
      expect(find.textContaining('끝까지 재생함'), findsOneWidget);

      await tester.pumpAndSettle();
      final deleteButton = find.byTooltip('integration.md 삭제');
      await tester.ensureVisible(deleteButton);
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '삭제'));
      await tester.pumpAndSettle();

      expect(find.text('들을 문서를 가져와 보세요'), findsOneWidget);
      expect(await repository.listDocuments(), isEmpty);
      expect(await internalCopy.exists(), isFalse);
      expect(await sourceFile.readAsString(), markdown);
    },
  );
}

Future<LocalDocumentRepository> _openRepository(
  Directory applicationRoot,
) async {
  final database = await DocumentDatabase.open(
    path: p.join(applicationRoot.path, 'markspeak.sqlite3'),
  );
  return LocalDocumentRepository(
    metadataStore: database,
    fileStore: IoDocumentFileStore(rootDirectory: applicationRoot),
    idGenerator: () => 'integration-document',
    clock: () => DateTime.utc(2026, 7, 17, 4),
  );
}

Widget _testApp({
  required LocalDocumentRepository repository,
  required DocumentPicker picker,
  required _FakeSpeechEngine engine,
}) {
  return ProviderScope(
    overrides: [
      documentRepositoryProvider.overrideWith((ref) async => repository),
      documentPickerProvider.overrideWithValue(picker),
      speechEngineFactoryProvider.overrideWithValue(() => engine),
    ],
    child: const MarkdownVoiceApp(),
  );
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    if (condition()) {
      await tester.pump();
      return;
    }
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('Timed out while waiting for the integration flow to settle.');
}

final class _SingleDocumentPicker implements DocumentPicker {
  _SingleDocumentPicker(this._source);

  final DocumentImportSource _source;
  bool _selected = false;

  @override
  Future<DocumentImportSource?> pickMarkdownDocument() async {
    if (_selected) {
      return null;
    }
    _selected = true;
    return _source;
  }
}

final class _NullDocumentPicker implements DocumentPicker {
  @override
  Future<DocumentImportSource?> pickMarkdownDocument() async => null;
}

final class _FakeSpeechEngine implements SpeechEngine {
  final calls = <SpeechUtterance>[];
  final _events = StreamController<SpeechEngineEvent>.broadcast(sync: true);
  bool isDisposed = false;

  @override
  Stream<SpeechEngineEvent> get events => _events.stream;

  @override
  Future<void> configure(VoiceConfiguration configuration) async {}

  void complete(String utteranceId) {
    _events.add(SpeechEngineEvent.completed(utteranceId));
  }

  @override
  Future<void> dispose() async {
    await _events.close();
    isDisposed = true;
  }

  @override
  Future<SpeechEngineCapabilities> getCapabilities() async {
    return const SpeechEngineCapabilities(supportsRangeProgress: false);
  }

  @override
  Future<List<InstalledVoice>> getInstalledVoices() async => const [];

  @override
  Future<void> speak(SpeechUtterance utterance) async {
    calls.add(utterance);
  }

  @override
  Future<void> stop() async {}
}
