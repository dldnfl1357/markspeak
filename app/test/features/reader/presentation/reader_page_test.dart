import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/playback/domain/playback_progress.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';
import 'package:markdown_voice/features/reader/domain/speech_segment.dart';
import 'package:markdown_voice/features/settings/domain/reader_preferences.dart';

import '../../../support/fake_document_repository.dart';
import '../../../support/fake_reader_dependencies.dart';
import '../../../support/fake_speech_engine.dart';
import '../../../support/test_app.dart';

void main() {
  testWidgets('restores saved progress and keeps the play label in sync', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final repository = FakeDocumentRepository(
      documents: [
        fakeOpenedDocument(
          markdown: '# 첫 구간\n\n두 번째 구간\n\n세 번째 구간',
          progress: PlaybackProgress(
            documentId: 'document-a',
            segmentIndex: 1,
            segmentOffset: 0,
            completed: false,
            updatedAt: DateTime.utc(2026, 7, 16),
          ),
        ),
      ],
    );
    final engine = FakeSpeechEngine();
    await tester.pumpWidget(
      readerTestApp(
        documentId: 'document-a',
        repository: repository,
        engine: engine,
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('구간 2 / 3'), findsOneWidget);
    expect(find.text('재생'), findsOneWidget);
    expect(find.bySemanticsLabel('문서 재생 진행률'), findsOneWidget);
    expect(find.bySemanticsLabel('현재 읽을 구간: 두 번째 구간'), findsOneWidget);
    expect(find.bySemanticsLabel('이전 구간'), findsOneWidget);
    expect(find.bySemanticsLabel('다음 구간'), findsOneWidget);
    expect(find.bySemanticsLabel('재생 정지'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('이전 구간'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );

    await tester.tap(find.byKey(const Key('playback-primary')));
    await tester.pump();
    expect(engine.calls.single.text, '두 번째 구간');
    expect(find.text('일시정지'), findsOneWidget);

    await tester.tap(find.byKey(const Key('playback-primary')));
    await tester.pump();
    expect(find.text('계속 재생'), findsOneWidget);
    expect(engine.stopCalls, 2);
    semantics.dispose();
  });

  testWidgets('empty document explains why playback is disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      readerTestApp(
        documentId: 'document-a',
        repository: FakeDocumentRepository(
          documents: [fakeOpenedDocument(markdown: '')],
        ),
        engine: FakeSpeechEngine(),
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('빈 Markdown 문서예요.'), findsOneWidget);
    expect(find.text('이 문서에는 음성으로 읽을 내용이 없어요.'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('playback-primary')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('leaving foreground pauses playback without auto-resume', (
    tester,
  ) async {
    final engine = FakeSpeechEngine();
    await tester.pumpWidget(
      readerTestApp(
        documentId: 'document-a',
        repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
        engine: engine,
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('playback-primary')));
    await tester.pumpAndSettle();

    try {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();

      expect(find.text('계속 재생'), findsOneWidget);
      expect(engine.stopCalls, 2);
      expect(engine.calls, hasLength(1));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('계속 재생'), findsOneWidget);
      expect(engine.stopCalls, 2);
      expect(engine.calls, hasLength(1));
    } finally {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    }
  });

  testWidgets(
    'configuration failure disables controls until settings reprepare playback',
    (tester) async {
      final engine = FakeSpeechEngine(
        configureErrors: const [SpeechEngineException('configuration_failed')],
      );
      await tester.pumpWidget(
        readerTestApp(
          documentId: 'document-a',
          repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
          engine: engine,
          preferencesStore: MemoryReaderPreferencesStore(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('음성 설정을 적용하지 못했어요. 다른 음성을 선택해 주세요.'), findsOneWidget);
      expect(find.text('재생 준비 필요'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('playback-primary')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('reader-settings')))
            .onPressed,
        isNotNull,
      );

      await tester.tap(find.byKey(const Key('reader-settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-apply')));
      await tester.pumpAndSettle();

      expect(find.text('재생'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('playback-primary')))
            .onPressed,
        isNotNull,
      );
      expect(engine.configurations, hasLength(2));
    },
  );

  testWidgets('code policy setting recompiles speech and is persisted', (
    tester,
  ) async {
    const markdown = '```dart\nfinal answer = 42;\n```\n\n설명 문단';
    final preferencesStore = MemoryReaderPreferencesStore();
    await tester.pumpWidget(
      readerTestApp(
        documentId: 'document-a',
        repository: FakeDocumentRepository(
          documents: [fakeOpenedDocument(markdown: markdown)],
        ),
        engine: FakeSpeechEngine(),
        preferencesStore: preferencesStore,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('코드 블록 건너뜀'), findsOneWidget);
    await tester.tap(find.byKey(const Key('reader-settings')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('원문 읽기'));
    await tester.tap(find.byKey(const Key('settings-apply')));
    await tester.pumpAndSettle();

    expect(preferencesStore.saveCalls, 1);
    expect(
      preferencesStore.preferences.codeBlockPolicy,
      CodeBlockPolicy.readAloud,
    );
    expect(find.text('final answer = 42;'), findsWidgets);
  });

  testWidgets('remote images render only their alt text placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      readerTestApp(
        documentId: 'document-a',
        repository: FakeDocumentRepository(
          documents: [
            fakeOpenedDocument(
              markdown:
                  '![구조도](https://example.com/private.png)\n\n[문서 링크](https://example.com)',
            ),
          ],
        ),
        engine: FakeSpeechEngine(),
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('이미지: 구조도'), findsOneWidget);
    expect(find.text('문서 링크'), findsOneWidget);
    expect(find.byType(SelectionArea), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text keeps all core controls reachable without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      readerTestApp(
        documentId: 'document-a',
        repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
        engine: FakeSpeechEngine(),
        preferencesStore: MemoryReaderPreferencesStore(),
        textScale: 2,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('이전 구간'), findsOneWidget);
    expect(find.byTooltip('다음 구간'), findsOneWidget);
    expect(find.byTooltip('재생 정지'), findsOneWidget);
    expect(find.byKey(const Key('playback-primary')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('playback-primary')));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing saved voice falls back once and clears the preference', (
    tester,
  ) async {
    final preferencesStore = MemoryReaderPreferencesStore(
      const ReaderPreferences(locale: 'ko-KR', voiceId: 'voice.missing'),
    );
    final engine = FakeSpeechEngine(
      installedVoices: const [
        InstalledVoice(id: 'voice.available', name: '기본 한국어', locale: 'ko-KR'),
      ],
    );
    await tester.pumpWidget(
      readerTestApp(
        documentId: 'document-a',
        repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
        engine: engine,
        preferencesStore: preferencesStore,
      ),
    );
    await tester.pumpAndSettle();

    expect(engine.configurations.single.voiceId, isNull);
    expect(preferencesStore.preferences.voiceId, isNull);
    expect(preferencesStore.saveCalls, 1);
    expect(find.textContaining('선택했던 음성을 사용할 수 없어'), findsOneWidget);
  });

  testWidgets(
    'network-required saved voice falls back and clears the preference',
    (tester) async {
      final preferencesStore = MemoryReaderPreferencesStore(
        const ReaderPreferences(locale: 'ko-KR', voiceId: 'voice.network'),
      );
      final engine = FakeSpeechEngine(
        installedVoices: const [
          InstalledVoice(
            id: 'voice.network',
            name: '온라인 한국어',
            locale: 'ko-KR',
            networkRequired: true,
          ),
        ],
      );
      await tester.pumpWidget(
        readerTestApp(
          documentId: 'document-a',
          repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
          engine: engine,
          preferencesStore: preferencesStore,
        ),
      );
      await tester.pumpAndSettle();

      expect(engine.configurations.single.voiceId, isNull);
      expect(preferencesStore.preferences.voiceId, isNull);
      expect(preferencesStore.saveCalls, 1);
      expect(find.textContaining('선택했던 음성을 사용할 수 없어'), findsOneWidget);
    },
  );

  testWidgets('settings show but disable a network-required voice', (
    tester,
  ) async {
    final engine = FakeSpeechEngine(
      installedVoices: const [
        InstalledVoice(id: 'voice.local', name: '오프라인 한국어', locale: 'ko-KR'),
        InstalledVoice(
          id: 'voice.network',
          name: '온라인 한국어',
          locale: 'ko-KR',
          networkRequired: true,
        ),
      ],
    );
    await tester.pumpWidget(
      readerTestApp(
        documentId: 'document-a',
        repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
        engine: engine,
        preferencesStore: MemoryReaderPreferencesStore(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('reader-settings')));
    await tester.pumpAndSettle();

    final localItem = tester.widget<DropdownMenuItem<String>>(
      find.byWidgetPredicate(
        (widget) =>
            widget is DropdownMenuItem<String> && widget.value == 'voice.local',
        skipOffstage: false,
      ),
    );
    final networkItem = tester.widget<DropdownMenuItem<String>>(
      find.byWidgetPredicate(
        (widget) =>
            widget is DropdownMenuItem<String> &&
            widget.value == 'voice.network',
        skipOffstage: false,
      ),
    );
    expect(localItem.enabled, isTrue);
    expect(networkItem.enabled, isFalse);
    expect(find.textContaining('온라인 필요', skipOffstage: false), findsOneWidget);
  });

  testWidgets('valid speech setting bounds open without a slider assertion', (
    tester,
  ) async {
    await tester.pumpWidget(
      readerTestApp(
        documentId: 'document-a',
        repository: FakeDocumentRepository(documents: [fakeOpenedDocument()]),
        engine: FakeSpeechEngine(),
        preferencesStore: MemoryReaderPreferencesStore(
          const ReaderPreferences(speechRate: 1, pitch: 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('reader-settings')));
    await tester.pumpAndSettle();

    expect(find.text('2.0배'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
