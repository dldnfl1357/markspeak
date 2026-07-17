import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_document_repository.dart';
import '../support/fake_reader_dependencies.dart';
import '../support/fake_speech_engine.dart';
import '../support/test_app.dart';

void main() {
  testWidgets('empty library meets automated accessibility guidelines', (
    tester,
  ) async {
    await _withSemantics(tester, () async {
      await tester.pumpWidget(
        markspeakTestApp(
          repository: FakeDocumentRepository(),
          picker: QueueDocumentPicker(),
          engine: FakeSpeechEngine(),
          preferencesStore: MemoryReaderPreferencesStore(),
        ),
      );
      await tester.pumpAndSettle();

      await _expectAccessibilityGuidelines(tester);
    });
  });

  testWidgets('document library meets automated accessibility guidelines', (
    tester,
  ) async {
    await _withSemantics(tester, () async {
      await tester.pumpWidget(
        markspeakTestApp(
          repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
          picker: QueueDocumentPicker(),
          engine: FakeSpeechEngine(),
          preferencesStore: MemoryReaderPreferencesStore(),
        ),
      );
      await tester.pumpAndSettle();

      await _expectAccessibilityGuidelines(tester);
    });
  });

  testWidgets('reader and playback controls meet accessibility guidelines', (
    tester,
  ) async {
    await _withSemantics(tester, () async {
      await tester.pumpWidget(
        readerTestApp(
          documentId: 'document-a',
          repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
          engine: FakeSpeechEngine(),
          preferencesStore: MemoryReaderPreferencesStore(),
        ),
      );
      await tester.pumpAndSettle();

      await _expectAccessibilityGuidelines(tester);
    });
  });

  testWidgets('reader meets accessibility guidelines in dark mode', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await _withSemantics(tester, () async {
      await tester.pumpWidget(
        readerTestApp(
          documentId: 'document-a',
          repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
          engine: FakeSpeechEngine(),
          preferencesStore: MemoryReaderPreferencesStore(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        Theme.of(
          tester.element(find.byKey(const Key('markdown-reader'))),
        ).brightness,
        Brightness.dark,
      );
      await _expectAccessibilityGuidelines(tester);
    });
  });

  testWidgets('reader settings meet automated accessibility guidelines', (
    tester,
  ) async {
    await _withSemantics(tester, () async {
      await tester.pumpWidget(
        readerTestApp(
          documentId: 'document-a',
          repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
          engine: FakeSpeechEngine(),
          preferencesStore: MemoryReaderPreferencesStore(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reader-settings')));
      await tester.pumpAndSettle();

      await _expectAccessibilityGuidelines(tester);
    });
  });

  testWidgets('privacy page meets automated accessibility guidelines', (
    tester,
  ) async {
    await _withSemantics(tester, () async {
      await tester.pumpWidget(
        markspeakTestApp(
          repository: FakeDocumentRepository(),
          picker: QueueDocumentPicker(),
          engine: FakeSpeechEngine(),
          preferencesStore: MemoryReaderPreferencesStore(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('privacy-and-support')));
      await tester.pumpAndSettle();

      await _expectAccessibilityGuidelines(tester);
    });
  });

  testWidgets('core flow remains reachable at 200 percent text scaling', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _withSemantics(tester, () async {
      await tester.pumpWidget(
        markspeakTestApp(
          repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
          picker: QueueDocumentPicker(),
          engine: FakeSpeechEngine(),
          preferencesStore: MemoryReaderPreferencesStore(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('document-list')), findsOneWidget);
      expect(find.byKey(const Key('import-document-fab')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('sample.md'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reader-settings')), findsOneWidget);
      expect(find.byKey(const Key('playback-primary')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('playback-primary')));
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('reader-settings')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-apply')), findsOneWidget);
      expect(find.byTooltip('설정 닫기'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('설정 닫기'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('privacy-and-support')));
      await tester.pumpAndSettle();
      expect(find.text('MarkSpeak 개인정보처리 안내'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

Future<void> _withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final semantics = tester.ensureSemantics();
  try {
    await body();
  } finally {
    semantics.dispose();
  }
}

Future<void> _expectAccessibilityGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}
