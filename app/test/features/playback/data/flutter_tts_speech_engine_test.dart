import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/playback/data/flutter_tts_speech_engine.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_tts');
  final platformCalls = <MethodCall>[];
  final platformResults = <String, Object?>{};
  final platformErrors = <String, Object>{};

  setUp(() {
    platformCalls.clear();
    platformResults.clear();
    platformErrors.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          platformCalls.add(call);
          final error = platformErrors[call.method];
          if (error != null) {
            throw error;
          }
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

  test('normalizes Android speech error numbers to app-owned codes', () async {
    const cases = [
      (
        message: 'Error from TextToSpeech (speak) - -9',
        expected: 'voice_data_missing',
      ),
      (
        message: 'Error from TextToSpeech (speak) - -7',
        expected: 'speech_network_unavailable',
      ),
      (
        message: 'Error from TextToSpeech (speak) - -6',
        expected: 'speech_network_unavailable',
      ),
      (
        message: 'Error from TextToSpeech (speak) - -5',
        expected: 'speech_output_failed',
      ),
      (
        message: 'Error from TextToSpeech (speak) - -4',
        expected: 'speech_service_unavailable',
      ),
      (
        message: 'Error from TextToSpeech (speak) - -3',
        expected: 'speech_synthesis_failed',
      ),
      (
        message: 'Error from TextToSpeech (speak) - -8',
        expected: 'speech_request_invalid',
      ),
      (
        message: 'Error from TextToSpeech (speak) - -1',
        expected: 'platform_speech_error',
      ),
      (
        message: 'unrecognized platform failure',
        expected: 'platform_speech_error',
      ),
    ];
    final engine = FlutterTtsSpeechEngine();
    final events = <SpeechEngineEvent>[];
    final subscription = engine.events.listen(events.add);

    for (var index = 0; index < cases.length; index++) {
      final testCase = cases[index];
      await engine.speak(
        SpeechUtterance(id: 'error-$index', text: 'fixed test utterance'),
      );
      await _sendPluginCallback(MethodCall('speak.onError', testCase.message));
      final failure = events.last as SpeechFailedEvent;
      expect(failure.utteranceId, 'error-$index');
      expect(failure.code, testCase.expected);
      expect(failure.code, isNot(contains('TextToSpeech')));
    }
    expect(events, hasLength(cases.length));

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

  for (final staleTerminalMethod in const [
    'speak.onCancel',
    'speak.onComplete',
  ]) {
    test(
      'does not attribute late $staleTerminalMethod to the next utterance',
      () async {
        final engine = FlutterTtsSpeechEngine();
        final events = <SpeechEngineEvent>[];
        final subscription = engine.events.listen(events.add);

        await engine.speak(
          const SpeechUtterance(id: 'stopped', text: '중단할 문장'),
        );
        await engine.stop();
        await engine.speak(
          const SpeechUtterance(id: 'successor', text: '다음 문장'),
        );

        await _sendPluginCallback(MethodCall(staleTerminalMethod));
        await _sendPluginCallback(const MethodCall('speak.onStart'));
        await _sendPluginCallback(const MethodCall('speak.onComplete'));

        expect(events.map((event) => (event.utteranceId, event.kind)), [
          ('stopped', SpeechEngineEventKind.cancelled),
          ('successor', SpeechEngineEventKind.started),
          ('successor', SpeechEngineEventKind.completed),
        ]);

        await subscription.cancel();
        await engine.dispose();
      },
    );
  }

  test(
    'drains an automatically stopped utterance before its successor',
    () async {
      final engine = FlutterTtsSpeechEngine();
      final events = <SpeechEngineEvent>[];
      final subscription = engine.events.listen(events.add);

      await engine.speak(const SpeechUtterance(id: 'first', text: '첫 문장'));
      await engine.speak(const SpeechUtterance(id: 'second', text: '둘째 문장'));

      await _sendPluginCallback(const MethodCall('speak.onCancel'));
      await _sendPluginCallback(const MethodCall('speak.onStart'));
      await _sendPluginCallback(const MethodCall('speak.onComplete'));

      expect(events.map((event) => (event.utteranceId, event.kind)), [
        ('first', SpeechEngineEventKind.cancelled),
        ('second', SpeechEngineEventKind.started),
        ('second', SpeechEngineEventKind.completed),
      ]);
      expect(platformCalls.map((call) => call.method), [
        'speak',
        'stop',
        'speak',
      ]);

      await subscription.cancel();
      await engine.dispose();
    },
  );

  test('removes a rejected utterance from the callback queue', () async {
    platformResults['speak'] = 0;
    final engine = FlutterTtsSpeechEngine();
    final events = <SpeechEngineEvent>[];
    final subscription = engine.events.listen(events.add);

    await expectLater(
      engine.speak(const SpeechUtterance(id: 'rejected', text: '거부할 문장')),
      throwsA(
        isA<SpeechEngineException>().having(
          (error) => error.code,
          'code',
          'speak_rejected',
        ),
      ),
    );

    platformResults['speak'] = 1;
    await engine.speak(const SpeechUtterance(id: 'accepted', text: '재생할 문장'));
    await _sendPluginCallback(const MethodCall('speak.onStart'));
    await _sendPluginCallback(const MethodCall('speak.onComplete'));

    expect(events.map((event) => (event.utteranceId, event.kind)), [
      ('rejected', SpeechEngineEventKind.failed),
      ('accepted', SpeechEngineEventKind.started),
      ('accepted', SpeechEngineEventKind.completed),
    ]);

    await subscription.cancel();
    await engine.dispose();
  });

  test('removes a failed plugin call from the callback queue', () async {
    platformErrors['speak'] = PlatformException(code: 'channel_failed');
    final engine = FlutterTtsSpeechEngine();
    final events = <SpeechEngineEvent>[];
    final subscription = engine.events.listen(events.add);

    await expectLater(
      engine.speak(const SpeechUtterance(id: 'failed', text: '실패할 문장')),
      throwsA(
        isA<SpeechEngineException>().having(
          (error) => error.code,
          'code',
          'speak_failed',
        ),
      ),
    );

    platformErrors.clear();
    await engine.speak(const SpeechUtterance(id: 'recovered', text: '복구 문장'));
    await _sendPluginCallback(const MethodCall('speak.onStart'));
    await _sendPluginCallback(const MethodCall('speak.onComplete'));

    expect(events.map((event) => (event.utteranceId, event.kind)), [
      ('failed', SpeechEngineEventKind.failed),
      ('recovered', SpeechEngineEventKind.started),
      ('recovered', SpeechEngineEventKind.completed),
    ]);

    await subscription.cancel();
    await engine.dispose();
  });

  test(
    'does not let a failed stop block the successor callback queue',
    () async {
      platformErrors['stop'] = PlatformException(code: 'channel_failed');
      final engine = FlutterTtsSpeechEngine();
      final events = <SpeechEngineEvent>[];
      final subscription = engine.events.listen(events.add);

      await engine.speak(const SpeechUtterance(id: 'stuck', text: '멈춤 실패'));
      await expectLater(
        engine.stop(),
        throwsA(
          isA<SpeechEngineException>().having(
            (error) => error.code,
            'code',
            'stop_failed',
          ),
        ),
      );

      platformErrors.clear();
      await engine.speak(const SpeechUtterance(id: 'successor', text: '후속 문장'));
      await _sendPluginCallback(const MethodCall('speak.onStart'));
      await _sendPluginCallback(const MethodCall('speak.onComplete'));

      expect(events.map((event) => (event.utteranceId, event.kind)), [
        ('stuck', SpeechEngineEventKind.failed),
        ('successor', SpeechEngineEventKind.started),
        ('successor', SpeechEngineEventKind.completed),
      ]);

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

  test('maps a rejected stop result and terminalizes the utterance', () async {
    platformResults['stop'] = 0;
    final engine = FlutterTtsSpeechEngine();
    final events = <SpeechEngineEvent>[];
    final subscription = engine.events.listen(events.add);
    await engine.speak(
      const SpeechUtterance(id: 'utterance-stop-failure', text: '정지 실패'),
    );

    await expectLater(
      engine.stop(),
      throwsA(
        isA<SpeechEngineException>().having(
          (error) => error.code,
          'code',
          'stop_failed',
        ),
      ),
    );
    await null;

    expect(events, hasLength(1));
    expect(events.single, isA<SpeechFailedEvent>());
    expect((events.single as SpeechFailedEvent).code, 'stop_failed');

    platformResults['stop'] = 1;
    await subscription.cancel();
    await engine.dispose();
  });

  test('dispose closes events even when the platform stop fails', () async {
    platformResults['stop'] = false;
    final engine = FlutterTtsSpeechEngine();
    var eventsClosed = false;
    final subscription = engine.events.listen(
      (_) {},
      onDone: () => eventsClosed = true,
    );

    await expectLater(
      engine.dispose(),
      throwsA(
        isA<SpeechEngineException>().having(
          (error) => error.code,
          'code',
          'stop_failed',
        ),
      ),
    );

    expect(eventsClosed, isTrue);
    await expectLater(
      engine.configure(const VoiceConfiguration(locale: 'ko-KR')),
      throwsA(
        isA<SpeechEngineException>().having(
          (error) => error.code,
          'code',
          'engine_disposed',
        ),
      ),
    );
    await engine.dispose();
    await subscription.cancel();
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
