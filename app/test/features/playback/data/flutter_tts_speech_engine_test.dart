import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/playback/data/flutter_tts_speech_engine.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_tts');
  final platformCalls = <MethodCall>[];

  setUp(() {
    platformCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          platformCalls.add(call);
          return switch (call.method) {
            'getVoices' => [
              {
                'name': 'Korean Voice',
                'locale': 'ko-KR',
                'identifier': 'voice.ko-KR',
                'network_required': false,
              },
            ],
            'speak' ||
            'stop' ||
            'setLanguage' ||
            'setSpeechRate' ||
            'setPitch' ||
            'setVolume' ||
            'setVoice' => 1,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('normalizes plugin callbacks for the active utterance', () async {
    final engine = FlutterTtsSpeechEngine();
    final events = <SpeechEngineEvent>[];
    final subscription = engine.events.listen(events.add);

    await engine.speak(
      const SpeechUtterance(id: 'utterance-1', text: '테스트 문장'),
    );
    await _sendPluginCallback(const MethodCall('speak.onStart'));
    await _sendPluginCallback(
      const MethodCall('speak.onProgress', {
        'text': '테스트 문장',
        'start': 0,
        'end': 2,
        'word': '테스트',
      }),
    );
    await _sendPluginCallback(const MethodCall('speak.onComplete'));

    expect(events.map((event) => event.kind), [
      SpeechEngineEventKind.started,
      SpeechEngineEventKind.progress,
      SpeechEngineEventKind.completed,
    ]);
    final progress = events[1] as SpeechProgressEvent;
    expect((progress.start, progress.end), (0, 2));

    await subscription.cancel();
    await engine.dispose();
  });

  test('maps voices and emits one cancellation when stopped', () async {
    final engine = FlutterTtsSpeechEngine();
    final events = <SpeechEngineEvent>[];
    final subscription = engine.events.listen(events.add);

    final voices = await engine.getInstalledVoices();
    expect(voices.single.id, 'voice.ko-KR');
    expect(voices.single.locale, 'ko-KR');
    expect(voices.single.networkRequired, isFalse);

    await engine.configure(
      const VoiceConfiguration(locale: 'ko-KR', voiceId: 'voice.ko-KR'),
    );
    expect(
      platformCalls.where((call) => call.method == 'setVoice').single.arguments,
      {'identifier': 'voice.ko-KR'},
    );

    await engine.speak(
      const SpeechUtterance(id: 'utterance-2', text: '정지 테스트'),
    );
    await engine.stop();
    await _sendPluginCallback(const MethodCall('speak.onCancel'));

    expect(
      events.where((event) => event.kind == SpeechEngineEventKind.cancelled),
      hasLength(1),
    );

    await subscription.cancel();
    await engine.dispose();
  });
}

Future<void> _sendPluginCallback(MethodCall call) async {
  final ByteData message = const StandardMethodCodec().encodeMethodCall(call);
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage('flutter_tts', message, (_) {});
  await null;
}
