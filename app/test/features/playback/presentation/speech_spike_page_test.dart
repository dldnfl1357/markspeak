import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';
import 'package:markdown_voice/features/playback/presentation/speech_spike_page.dart';

import '../../../support/fake_speech_engine.dart';

void main() {
  testWidgets('plays Korean and shows normalized callback state', (
    tester,
  ) async {
    final engine = FakeSpeechEngine();
    await tester.pumpWidget(
      MaterialApp(home: SpeechSpikePage(speechEngine: engine)),
    );

    await tester.tap(find.byKey(const Key('play-korean')));
    await tester.pump();

    expect(engine.configurations.single.locale, 'ko-KR');
    expect(engine.calls.single.text, contains('안녕하세요'));

    final utteranceId = engine.calls.single.id;
    engine.emit(SpeechEngineEvent.started(utteranceId));
    await tester.pump();
    expect(find.text('상태: 재생 중'), findsOneWidget);

    engine.complete(utteranceId);
    await tester.pump();
    expect(find.text('상태: 재생 완료'), findsOneWidget);
    expect(find.text('$utteranceId: completed'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('plays English and exposes a stop control', (tester) async {
    final engine = FakeSpeechEngine();
    await tester.pumpWidget(
      MaterialApp(home: SpeechSpikePage(speechEngine: engine)),
    );

    await tester.tap(find.byKey(const Key('play-english')));
    await tester.pump();
    expect(engine.configurations.single.locale, 'en-US');
    expect(engine.calls.single.text, startsWith('Hello'));

    await tester.tap(find.byKey(const Key('stop-speech')));
    await tester.pump();
    expect(engine.stopCalls, 1);
    expect(find.text('상태: 정지됨'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
