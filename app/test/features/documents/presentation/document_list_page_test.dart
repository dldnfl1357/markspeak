import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/documents/domain/document_failure.dart';
import 'package:markdown_voice/features/playback/domain/playback_progress.dart';

import '../../../support/fake_document_repository.dart';
import '../../../support/fake_reader_dependencies.dart';
import '../../../support/fake_speech_engine.dart';
import '../../../support/test_app.dart';

void main() {
  testWidgets(
    'privacy and support notice is available without a network link',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        markspeakTestApp(
          repository: FakeDocumentRepository(),
          picker: QueueDocumentPicker(),
          engine: FakeSpeechEngine(),
          preferencesStore: MemoryReaderPreferencesStore(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('개인정보 및 지원'), findsOneWidget);
      await tester.tap(find.byKey(const Key('privacy-and-support')));
      await tester.pumpAndSettle();

      expect(find.text('MarkSpeak 개인정보처리 안내'), findsOneWidget);
      expect(find.textContaining('사용자 데이터를 수집하거나 전송하지 않습니다'), findsOneWidget);
      expect(find.textContaining('외부 원본은 수정하거나 삭제하지 않습니다'), findsOneWidget);
      expect(find.textContaining('운영체제 TTS 엔진'), findsOneWidget);
      expect(
        find.text('https://github.com/dldnfl1357/markspeak/issues'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('MarkSpeak 공개 지원 주소'), findsOneWidget);

      semantics.dispose();
    },
  );

  testWidgets('empty library imports a Markdown file and opens the reader', (
    tester,
  ) async {
    final repository = FakeDocumentRepository();
    final picker = QueueDocumentPicker([
      MemoryDocumentImportSource(
        displayName: '새 문서.md',
        markdown: '# 새 문서\n\n본문을 읽습니다.',
      ),
    ]);
    final engine = FakeSpeechEngine();
    await tester.pumpWidget(
      markspeakTestApp(
        repository: repository,
        picker: picker,
        engine: engine,
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('들을 문서를 가져와 보세요'), findsOneWidget);
    await tester.tap(find.byKey(const Key('import-document-empty')));
    await tester.pumpAndSettle();

    expect(picker.calls, 1);
    expect(find.text('새 문서.md'), findsOneWidget);
    expect(find.text('구간 1 / 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('playback-primary')));
    await tester.pump();
    expect(engine.calls.single.text, '새 문서');
    expect(find.text('일시정지'), findsOneWidget);

    engine.complete(engine.calls.single.id);
    await tester.pump();
    await tester.pump();
    expect(engine.calls, hasLength(2));
    expect(engine.calls.last.text, '본문을 읽습니다.');
    expect(repository.savedProgress.single.segmentIndex, 1);
  });

  testWidgets('library shows file metadata and saved progress', (tester) async {
    final semantics = tester.ensureSemantics();
    final progress = PlaybackProgress(
      documentId: 'document-a',
      segmentIndex: 2,
      segmentOffset: 0,
      completed: false,
      updatedAt: DateTime.utc(2026, 7, 16, 10),
    );
    final repository = FakeDocumentRepository(
      documents: [fakeOpenedDocument(progress: progress)],
    );
    await tester.pumpWidget(
      markspeakTestApp(
        repository: repository,
        picker: QueueDocumentPicker(),
        engine: FakeSpeechEngine(),
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('document-list')), findsOneWidget);
    expect(find.text('sample.md'), findsOneWidget);
    expect(find.textContaining('3번째 구간부터 이어 듣기'), findsOneWidget);
    expect(find.textContaining('B'), findsOneWidget);
    expect(find.bySemanticsLabel('sample.md, 3번째 구간부터 이어 듣기'), findsOneWidget);
    expect(find.bySemanticsLabel('sample.md 삭제'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('sample.md 삭제'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    semantics.dispose();
  });

  testWidgets('delete confirmation removes only the library item', (
    tester,
  ) async {
    final repository = FakeDocumentRepository(
      documents: [fakeOpenedDocument()],
    );
    await tester.pumpWidget(
      markspeakTestApp(
        repository: repository,
        picker: QueueDocumentPicker(),
        engine: FakeSpeechEngine(),
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('sample.md 삭제'));
    await tester.pumpAndSettle();
    expect(find.text('문서를 삭제할까요?'), findsOneWidget);
    expect(find.textContaining('원본 파일은 삭제하지 않아요'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '삭제'));
    await tester.pumpAndSettle();

    expect(find.text('들을 문서를 가져와 보세요'), findsOneWidget);
    expect(await repository.listDocuments(), isEmpty);
  });

  testWidgets('picker cancellation keeps the empty state', (tester) async {
    final picker = QueueDocumentPicker([null]);
    await tester.pumpWidget(
      markspeakTestApp(
        repository: FakeDocumentRepository(),
        picker: picker,
        engine: FakeSpeechEngine(),
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('import-document-empty')));
    await tester.pumpAndSettle();

    expect(picker.calls, 1);
    expect(find.text('들을 문서를 가져와 보세요'), findsOneWidget);
  });

  testWidgets('import failure gives an actionable UTF-8 message', (
    tester,
  ) async {
    final repository = FakeDocumentRepository()
      ..importError = const InvalidDocumentEncodingFailure();
    await tester.pumpWidget(
      markspeakTestApp(
        repository: repository,
        picker: QueueDocumentPicker([
          MemoryDocumentImportSource(
            displayName: 'legacy.md',
            markdown: 'content',
          ),
        ]),
        engine: FakeSpeechEngine(),
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('import-document-empty')));
    await tester.pumpAndSettle();

    expect(find.textContaining('UTF-8로 저장된'), findsOneWidget);
    expect(find.text('들을 문서를 가져와 보세요'), findsOneWidget);
  });
}
