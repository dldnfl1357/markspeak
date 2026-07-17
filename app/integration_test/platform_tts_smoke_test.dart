import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:markdown_voice/features/playback/data/flutter_tts_speech_engine.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';

const _platformTtsSmokeEnabled = bool.fromEnvironment(
  'MARKSPEAK_PLATFORM_TTS_SMOKE',
);
const _callbackTimeout = Duration(seconds: 20);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // A native locale synthesis failure can leave an engine process unhealthy.
  // Probe cancellation first so that failure cannot mask the stop contract.
  testWidgets(
    'real platform stop emits one cancellation and ignores late terminals',
    (_) async {
      final engine = FlutterTtsSpeechEngine();
      try {
        final englishVoice = _offlineVoiceFor(
          await engine.getInstalledVoices(),
          'en-US',
        );
        await engine.configure(
          VoiceConfiguration(
            locale: 'en-US',
            voiceId: englishVoice.id,
            speechRate: 0.4,
          ),
        );
        const utterance = SpeechUtterance(
          id: 'platform-smoke-stop',
          text:
              'This longer sentence is intentionally stopped after speech '
              'starts so the native cancellation callback can be checked.',
        );
        final events = <SpeechEngineEvent>[];
        final started = Completer<void>();
        final terminal = Completer<SpeechEngineEvent>();
        final subscription = engine.events
            .where((event) => event.utteranceId == utterance.id)
            .listen((event) {
              events.add(event);
              if (event.kind == SpeechEngineEventKind.started &&
                  !started.isCompleted) {
                started.complete();
              }
              if (_isTerminal(event) && !terminal.isCompleted) {
                terminal.complete(event);
              }
            });
        try {
          await engine.speak(utterance);
          await started.future.timeout(_callbackTimeout);
          await engine.stop();
          final terminalEvent = await terminal.future.timeout(_callbackTimeout);
          expect(terminalEvent.kind, SpeechEngineEventKind.cancelled);
          await Future<void>.delayed(const Duration(milliseconds: 500));
          expect(events.first.kind, SpeechEngineEventKind.started);
          expect(events.last.kind, SpeechEngineEventKind.cancelled);
          expect(events.where(_isTerminal), hasLength(1));
        } finally {
          await subscription.cancel();
        }
      } finally {
        await engine.dispose();
      }
    },
    skip: !_platformTtsSmokeEnabled,
  );

  testWidgets(
    'real platform TTS completes fixed Korean and English utterances',
    (_) async {
      final engine = FlutterTtsSpeechEngine();
      try {
        final voices = await engine.getInstalledVoices();
        expect(voices, isNotEmpty);
        expect(
          voices.every(
            (voice) =>
                voice.id.trim().isNotEmpty &&
                voice.name.trim().isNotEmpty &&
                voice.locale.trim().isNotEmpty,
          ),
          isTrue,
        );
        expect(
          voices.map((voice) => voice.id).toSet(),
          hasLength(voices.length),
        );
        final koreanVoice = _offlineVoiceFor(voices, 'ko-KR');
        final englishVoice = _offlineVoiceFor(voices, 'en-US');

        final capabilities = await engine.getCapabilities();
        expect(capabilities.supportsRangeProgress, isFalse);
        if (Platform.isAndroid) {
          final maxInputLength = capabilities.maxInputLength;
          if (maxInputLength != null) {
            expect(maxInputLength, greaterThan(0));
          }
        }

        await _expectCompleted(
          engine,
          configuration: VoiceConfiguration(
            locale: 'en-US',
            voiceId: englishVoice.id,
          ),
          utterance: const SpeechUtterance(
            id: 'platform-smoke-english',
            text: 'Hello. This is the MarkSpeak speech playback check.',
          ),
        );
        await _expectCompleted(
          engine,
          configuration: VoiceConfiguration(
            locale: 'ko-KR',
            voiceId: koreanVoice.id,
          ),
          utterance: const SpeechUtterance(
            id: 'platform-smoke-korean',
            text: '안녕하세요. 마크스피크 음성 재생 확인입니다.',
          ),
        );
      } finally {
        await engine.dispose();
      }
    },
    skip: !_platformTtsSmokeEnabled,
  );
}

Future<void> _expectCompleted(
  SpeechEngine engine, {
  required VoiceConfiguration configuration,
  required SpeechUtterance utterance,
}) async {
  await engine.configure(configuration);
  for (var attempt = 0; attempt < 2; attempt++) {
    final attemptedUtterance = attempt == 0
        ? utterance
        : SpeechUtterance(id: '${utterance.id}-retry', text: utterance.text);
    final terminalEvent = await _completionAttempt(engine, attemptedUtterance);
    if (terminalEvent.kind == SpeechEngineEventKind.completed) {
      return;
    }
    if (attempt == 1) {
      final errorCode = terminalEvent is SpeechFailedEvent
          ? terminalEvent.code
          : 'unexpected_${terminalEvent.kind.name}';
      fail('Platform TTS failed twice with normalized code: $errorCode');
    }
  }
}

Future<SpeechEngineEvent> _completionAttempt(
  SpeechEngine engine,
  SpeechUtterance utterance,
) async {
  final events = <SpeechEngineEvent>[];
  final terminal = Completer<SpeechEngineEvent>();
  final subscription = engine.events
      .where((event) => event.utteranceId == utterance.id)
      .listen((event) {
        events.add(event);
        if (_isTerminal(event) && !terminal.isCompleted) {
          terminal.complete(event);
        }
      });
  try {
    await engine.speak(utterance);
    final terminalEvent = await terminal.future.timeout(_callbackTimeout);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(events.where(_isTerminal), hasLength(1));
    if (terminalEvent.kind == SpeechEngineEventKind.completed) {
      expect(events.first.kind, SpeechEngineEventKind.started);
      expect(events.last.kind, SpeechEngineEventKind.completed);
      for (final progress in events.whereType<SpeechProgressEvent>()) {
        expect(progress.start, greaterThanOrEqualTo(0));
        expect(progress.end, greaterThanOrEqualTo(progress.start));
        expect(progress.end, lessThanOrEqualTo(utterance.text.length));
      }
    }
    return terminalEvent;
  } finally {
    await subscription.cancel();
  }
}

bool _isTerminal(SpeechEngineEvent event) {
  return switch (event.kind) {
    SpeechEngineEventKind.completed ||
    SpeechEngineEventKind.cancelled ||
    SpeechEngineEventKind.failed => true,
    SpeechEngineEventKind.started || SpeechEngineEventKind.progress => false,
  };
}

String _normalizedLocale(String locale) {
  return locale.trim().replaceAll('_', '-').toLowerCase();
}

InstalledVoice _offlineVoiceFor(List<InstalledVoice> voices, String locale) {
  final matchingVoices =
      voices
          .where(
            (voice) =>
                _normalizedLocale(voice.locale) == _normalizedLocale(locale) &&
                !voice.networkRequired,
          )
          .toList()
        ..sort((left, right) => left.id.compareTo(right.id));
  expect(
    matchingVoices,
    isNotEmpty,
    reason: 'No offline $locale voice was advertised by the platform.',
  );
  return matchingVoices.first;
}
