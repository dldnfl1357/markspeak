import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';

import '../../../support/fake_speech_engine.dart';

void main() {
  test('fake records calls and emits normalized events', () async {
    final engine = FakeSpeechEngine();
    final events = <SpeechEngineEvent>[];
    final subscription = engine.events.listen(events.add);
    const utterance = SpeechUtterance(id: 'utterance-1', text: '안녕하세요');

    await engine.configure(const VoiceConfiguration(locale: 'ko-KR'));
    await engine.speak(utterance);
    engine.emit(SpeechEngineEvent.started(utterance.id));
    engine.emit(SpeechEngineEvent.progress(utterance.id, start: 0, end: 2));
    engine.complete(utterance.id);
    await Future<void>.delayed(Duration.zero);

    expect(engine.configurations.single.locale, 'ko-KR');
    expect(engine.calls, [utterance]);
    expect(events.map((event) => event.kind), [
      SpeechEngineEventKind.started,
      SpeechEngineEventKind.progress,
      SpeechEngineEventKind.completed,
    ]);

    await subscription.cancel();
    await engine.dispose();
  });

  test('fake exposes capabilities, voices, and stop calls', () async {
    const voice = InstalledVoice(
      id: 'ko-default',
      name: 'Korean',
      locale: 'ko-KR',
    );
    final engine = FakeSpeechEngine(installedVoices: [voice]);

    expect(await engine.getInstalledVoices(), [voice]);
    expect((await engine.getCapabilities()).supportsRangeProgress, isTrue);

    await engine.stop();
    expect(engine.stopCalls, 1);

    await engine.dispose();
  });
}
