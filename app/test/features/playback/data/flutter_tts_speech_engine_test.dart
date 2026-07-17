import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/playback/data/flutter_tts_speech_engine.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_tts');
  final platformCalls = <MethodCall>[];
  final platformResults = <String, Object?>{};

  setUp(() {
    platformCalls.clear();
    platformResults.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          platformCalls.add(call);
          return switch (call.method) {
            'getVoices' => [
              {
                'name': 'Korean Voice',
                'locale': 'ko-KR',
                'identifier': 'voice.ko-KR',
                'network_required': '0',
                'features': 'embeddedTts',
              },
              {
                'name': 'Korean Network Voice',
                'locale': 'ko-KR',
                'identifier': 'voice.ko-KR.network',
                'network_required': '1',
                'features': 'networkTts',
              },
              {
                'name': 'Korean Missing Voice',
                'locale': 'ko-KR',
                'identifier': 'voice.ko-KR.missing',
                'network_required': '0',
                'features': 'embeddedTts\tnotInstalled',
              },
            ],
            'speak' ||
            'stop' ||
            'setLanguage' ||
            'setSpeechRate' ||
            'setPitch' ||
            'setVolume' ||
            'setVoice' => platformResults[call.method] ?? 1,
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

  test(
    'maps installed voices and emits one cancellation when stopped',
    () async {
      final engine = FlutterTtsSpeechEngine();
      final events = <SpeechEngineEvent>[];
      final subscription = engine.events.listen(events.add);

      final voices = await engine.getInstalledVoices();
      expect(voices, hasLength(2));
      expect(voices.first.id, 'voice.ko-KR');
      expect(voices.first.locale, 'ko-KR');
      expect(voices.first.networkRequired, isFalse);
      expect(voices.last.id, 'voice.ko-KR.network');
      expect(voices.last.networkRequired, isTrue);
      expect(voices.any((voice) => voice.id == 'voice.ko-KR.missing'), isFalse);

      await engine.configure(
        const VoiceConfiguration(locale: 'ko_KR', voiceId: 'voice.ko-KR'),
      );
      expect(
        platformCalls
            .where((call) => call.method == 'setVoice')
            .single
            .arguments,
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
    },
  );

  test('rejects a locale the platform cannot configure', () async {
    platformResults['setLanguage'] = 0;
    final engine = FlutterTtsSpeechEngine();

    await expectLater(
      engine.configure(const VoiceConfiguration(locale: 'missing-locale')),
      throwsA(
        isA<SpeechEngineException>().having(
          (error) => error.code,
          'code',
          'voice_unavailable',
        ),
      ),
    );
    expect(platformCalls.map((call) => call.method), ['setLanguage']);

    await engine.dispose();
  });

  test('rejects a voice the platform can no longer select', () async {
    platformResults['setVoice'] = 0;
    final engine = FlutterTtsSpeechEngine();

    await expectLater(
      engine.configure(
        const VoiceConfiguration(locale: 'ko-KR', voiceId: 'voice.ko-KR'),
      ),
      throwsA(
        isA<SpeechEngineException>().having(
          (error) => error.code,
          'code',
          'voice_unavailable',
        ),
      ),
    );

    await engine.dispose();
  });

  test('rejects an explicit network-required voice', () async {
    final engine = FlutterTtsSpeechEngine();

    await expectLater(
      engine.configure(
        const VoiceConfiguration(
          locale: 'ko-KR',
          voiceId: 'voice.ko-KR.network',
        ),
      ),
      throwsA(
        isA<SpeechEngineException>().having(
          (error) => error.code,
          'code',
          'voice_unavailable',
        ),
      ),
    );
    expect(platformCalls.map((call) => call.method), ['getVoices']);

    await engine.dispose();
  });

  test('rejects an explicit voice from another locale', () async {
    final engine = FlutterTtsSpeechEngine();

    await expectLater(
      engine.configure(
        const VoiceConfiguration(locale: 'en-US', voiceId: 'voice.ko-KR'),
      ),
      throwsA(
        isA<SpeechEngineException>().having(
          (error) => error.code,
          'code',
          'voice_unavailable',
        ),
      ),
    );
    expect(platformCalls.map((call) => call.method), ['getVoices']);

    await engine.dispose();
  });

  for (final method in const ['setSpeechRate', 'setPitch', 'setVolume']) {
    test('maps a rejected $method result to configuration failure', () async {
      platformResults[method] = 0;
      final engine = FlutterTtsSpeechEngine();

      await expectLater(
        engine.configure(const VoiceConfiguration(locale: 'ko-KR')),
        throwsA(
          isA<SpeechEngineException>().having(
            (error) => error.code,
            'code',
            'configuration_failed',
          ),
        ),
      );

      await engine.dispose();
    });
  }
}

Future<void> _sendPluginCallback(MethodCall call) async {
  final ByteData message = const StandardMethodCodec().encodeMethodCall(call);
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage('flutter_tts', message, (_) {});
  await null;
}
