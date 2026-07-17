import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/playback/application/playback_session.dart';
import 'package:markdown_voice/features/playback/domain/playback_progress.dart';
import 'package:markdown_voice/features/playback/domain/playback_state.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';
import 'package:markdown_voice/features/reader/domain/speech_segment.dart';

import '../../../support/fake_speech_engine.dart';

void main() {
  test('open prepares a document and enters ready', () async {
    final harness = _createHarness();

    await harness.open();

    expect(harness.session.state.status, PlaybackStatus.ready);
    expect(harness.session.state.documentId, 'document-a');
    expect(harness.session.state.segmentCount, 2);
    expect(harness.session.state.segmentIndex, 0);
    expect(harness.session.state.isPrepared, isTrue);
    expect(harness.engine.stopCalls, 1);
  });

  test(
    'configuration failure blocks playback until a fresh open succeeds',
    () async {
      final harness = _createHarness(
        configureErrors: const [SpeechEngineException('configuration_failed')],
      );

      await harness.open(
        voiceConfiguration: const VoiceConfiguration(locale: 'ko-KR'),
      );

      expect(harness.session.state.status, PlaybackStatus.error);
      expect(harness.session.state.errorCode, 'configuration_failed');
      expect(harness.session.state.isPrepared, isFalse);

      await Future.wait([
        harness.session.play(),
        harness.session.next(),
        harness.session.previous(),
      ]);

      expect(harness.engine.calls, isEmpty);
      expect(harness.session.state.segmentIndex, 0);
      expect(harness.session.state.status, PlaybackStatus.error);

      await harness.open(
        voiceConfiguration: const VoiceConfiguration(locale: 'ko-KR'),
      );
      await harness.session.play();

      expect(harness.session.state.isPrepared, isTrue);
      expect(harness.session.state.status, PlaybackStatus.playing);
      expect(harness.engine.calls, hasLength(1));
    },
  );

  test(
    'stop failure blocks controls until a fresh open stops the engine',
    () async {
      final harness = _createHarness(
        stopErrors: const [null, SpeechEngineException('stop_failed')],
      );
      await harness.open();
      await harness.session.play();

      await harness.session.pause();

      expect(harness.session.state.status, PlaybackStatus.error);
      expect(harness.session.state.errorCode, 'stop_failed');
      expect(harness.session.state.isPrepared, isFalse);

      await Future.wait([
        harness.session.play(),
        harness.session.next(),
        harness.session.previous(),
      ]);

      expect(harness.engine.calls, hasLength(1));
      expect(harness.session.state.segmentIndex, 0);

      await harness.open();
      await harness.session.play();

      expect(harness.session.state.isPrepared, isTrue);
      expect(harness.session.state.status, PlaybackStatus.playing);
      expect(harness.engine.calls, hasLength(2));
    },
  );

  test(
    'dispose closes state listeners despite platform cleanup failures',
    () async {
      final harness = _createHarness(
        stopErrors: const [null, SpeechEngineException('stop_failed')],
        disposeError: const SpeechEngineException('dispose_failed'),
      );
      await harness.open();
      var statesClosed = false;
      final subscription = harness.session.states.listen(
        (_) {},
        onDone: () => statesClosed = true,
      );

      await harness.session.dispose();

      expect(harness.engine.isDisposed, isTrue);
      expect(statesClosed, isTrue);
      await expectLater(harness.session.play(), throwsStateError);
      await subscription.cancel();
    },
  );

  test('duplicate concurrent play calls enqueue one utterance', () async {
    final harness = _createHarness();
    await harness.open();

    await Future.wait([harness.session.play(), harness.session.play()]);

    expect(harness.engine.calls, hasLength(1));
    expect(harness.session.state.status, PlaybackStatus.playing);
  });

  test('pause and resume restart the segment without range progress', () async {
    final harness = _createHarness(supportsRangeProgress: false);
    await harness.open(segments: [_segment('0123456789', 0)]);
    await harness.session.play();
    final stoppedUtteranceId = harness.engine.calls.single.id;
    harness.engine.emit(
      SpeechEngineEvent.progress(stoppedUtteranceId, start: 4, end: 6),
    );
    await _settleCallbacks();

    await harness.session.pause();
    await harness.session.resume();

    expect(harness.session.state.status, PlaybackStatus.playing);
    expect(harness.session.state.segmentOffset, 0);
    expect(harness.engine.calls, hasLength(2));
    expect(harness.engine.calls.last.text, '0123456789');

    harness.engine.complete(stoppedUtteranceId);
    await _settleCallbacks();
    expect(harness.session.state.status, PlaybackStatus.playing);
    expect(harness.progressStore.saved, isEmpty);
  });

  test('pause and resume use a trusted range offset when supported', () async {
    final harness = _createHarness();
    await harness.open(segments: [_segment('0123456789', 0)]);
    await harness.session.play();
    final firstId = harness.engine.calls.single.id;
    harness.engine.emit(SpeechEngineEvent.progress(firstId, start: 4, end: 6));
    await _settleCallbacks();

    await harness.session.pause();
    await harness.session.resume();

    expect(harness.engine.calls.last.text, '456789');
    expect(harness.session.state.segmentOffset, 4);
    final resumedId = harness.engine.calls.last.id;
    harness.engine.emit(
      SpeechEngineEvent.progress(resumedId, start: 2, end: 3),
    );
    await _settleCallbacks();
    expect(harness.session.state.segmentOffset, 6);
  });

  test(
    'leaving foreground pauses once and never resumes automatically',
    () async {
      final harness = _createHarness();
      await harness.open();
      await harness.session.play();

      await harness.session.handleLifecycle(PlaybackLifecycle.inactive);

      expect(harness.session.state.status, PlaybackStatus.paused);
      expect(harness.session.state.isPrepared, isTrue);
      expect(harness.engine.stopCalls, 2);

      await harness.session.handleLifecycle(PlaybackLifecycle.background);
      await harness.session.handleLifecycle(PlaybackLifecycle.detached);
      await harness.session.handleLifecycle(PlaybackLifecycle.foreground);

      expect(harness.session.state.status, PlaybackStatus.paused);
      expect(harness.engine.stopCalls, 2);
      expect(harness.engine.calls, hasLength(1));

      await harness.session.resume();
      expect(harness.session.state.status, PlaybackStatus.playing);
      expect(harness.engine.calls, hasLength(2));
    },
  );

  test('a late completion after stop is ignored', () async {
    final harness = _createHarness();
    await harness.open();
    await harness.session.play();
    final stoppedUtteranceId = harness.engine.calls.single.id;

    await harness.session.stop();
    harness.engine.complete(stoppedUtteranceId);
    await _settleCallbacks();

    expect(harness.session.state.status, PlaybackStatus.ready);
    expect(harness.session.state.segmentIndex, 0);
    expect(harness.engine.calls, hasLength(1));
    expect(harness.progressStore.saved, isEmpty);
  });

  test(
    'opening another document invalidates callbacks from the old one',
    () async {
      final harness = _createHarness();
      await harness.open();
      await harness.session.play();
      final oldUtteranceId = harness.engine.calls.single.id;

      await harness.open(
        documentId: 'document-b',
        segments: [_segment('문서 B', 0)],
      );
      harness.engine.complete(oldUtteranceId);
      await _settleCallbacks();

      expect(harness.session.state.status, PlaybackStatus.ready);
      expect(harness.session.state.documentId, 'document-b');
      expect(harness.session.state.segmentIndex, 0);
      expect(harness.progressStore.saved, isEmpty);

      await harness.session.play();
      expect(harness.engine.calls.last.text, '문서 B');
    },
  );

  test('an engine failure retries once and then enters error', () async {
    final harness = _createHarness();
    await harness.open(segments: [_segment('retry me', 0)]);
    await harness.session.play();
    final firstId = harness.engine.calls.single.id;

    harness.engine.fail(firstId, 'engine_crash');
    await _settleCallbacks();

    expect(harness.engine.calls, hasLength(2));
    expect(harness.session.state.status, PlaybackStatus.playing);
    final retryId = harness.engine.calls.last.id;
    expect(retryId, isNot(firstId));

    harness.engine.fail(retryId, 'engine_crash');
    await _settleCallbacks();

    expect(harness.engine.calls, hasLength(2));
    expect(harness.session.state.status, PlaybackStatus.error);
    expect(harness.session.state.errorCode, 'engine_crash');
    expect(harness.session.state.isPrepared, isTrue);
  });

  test('a synchronous speak exception also retries only once', () async {
    final harness = _createHarness(
      speakErrors: const [
        SpeechEngineException('speak_rejected'),
        SpeechEngineException('speak_rejected'),
      ],
    );
    await harness.open(segments: [_segment('retry me', 0)]);

    await harness.session.play();

    expect(harness.engine.calls, hasLength(2));
    expect(harness.session.state.status, PlaybackStatus.error);
    expect(harness.session.state.errorCode, 'speak_rejected');
  });

  test(
    'segment completion saves progress before speaking the next segment',
    () async {
      final harness = _createHarness();
      await harness.open();
      await harness.session.play();
      final firstId = harness.engine.calls.single.id;

      harness.engine.complete(firstId);
      harness.engine.complete(firstId);
      await _settleCallbacks();

      expect(harness.progressStore.saved, hasLength(1));
      expect(harness.progressStore.saved.single.segmentIndex, 1);
      expect(harness.progressStore.saved.single.completed, isFalse);
      expect(harness.session.state.segmentIndex, 1);
      expect(harness.session.state.status, PlaybackStatus.playing);
      expect(harness.engine.calls, hasLength(2));
      expect(harness.engine.calls.last.text, '두 번째 문장');
    },
  );

  test(
    'final completion persists completed state and play replays from start',
    () async {
      final harness = _createHarness();
      await harness.open(segments: [_segment('마지막 문장', 0)]);
      await harness.session.play();

      harness.engine.complete(harness.engine.calls.single.id);
      await _settleCallbacks();

      expect(harness.session.state.status, PlaybackStatus.completed);
      expect(harness.session.state.segmentIndex, 0);
      expect(harness.progressStore.saved.single.completed, isTrue);
      expect(harness.progressStore.saved.single.segmentIndex, 0);
      expect(
        harness.progressStore.saved.single.updatedAt,
        DateTime.utc(2026, 7, 16),
      );

      await harness.session.play();
      expect(harness.session.state.status, PlaybackStatus.playing);
      expect(harness.session.state.segmentIndex, 0);
      expect(harness.engine.calls, hasLength(2));
      expect(harness.engine.calls.last.text, '마지막 문장');
    },
  );

  test('progress persistence failure prevents advancing the queue', () async {
    final harness = _createHarness();
    harness.progressStore.error = StateError('database unavailable');
    await harness.open();
    await harness.session.play();

    harness.engine.complete(harness.engine.calls.single.id);
    await _settleCallbacks();

    expect(harness.session.state.status, PlaybackStatus.error);
    expect(harness.session.state.errorCode, 'progress_save_failed');
    expect(harness.session.state.segmentIndex, 0);
    expect(harness.session.state.isPrepared, isTrue);
    expect(harness.engine.calls, hasLength(1));
  });

  test('next and previous own queue navigation and preserve pause', () async {
    final harness = _createHarness();
    await harness.open(
      segments: [_segment('zero', 0), _segment('one', 1), _segment('two', 2)],
    );
    await harness.session.play();

    await harness.session.next();
    expect(harness.session.state.segmentIndex, 1);
    expect(harness.engine.calls.last.text, 'one');

    await harness.session.previous();
    expect(harness.session.state.segmentIndex, 0);
    expect(harness.engine.calls.last.text, 'zero');

    await harness.session.pause();
    final callCountWhilePaused = harness.engine.calls.length;
    await harness.session.next();
    expect(harness.session.state.status, PlaybackStatus.paused);
    expect(harness.session.state.segmentIndex, 1);
    expect(harness.engine.calls, hasLength(callCountWhilePaused));

    await harness.session.resume();
    expect(harness.engine.calls.last.text, 'one');
  });

  test('a missing configured voice falls back to the locale default', () async {
    final harness = _createHarness(
      installedVoices: const [
        InstalledVoice(id: 'voice.other', name: 'Other', locale: 'ko-KR'),
      ],
    );

    await harness.open(
      voiceConfiguration: const VoiceConfiguration(
        locale: 'ko-KR',
        voiceId: 'voice.missing',
        speechRate: 0.7,
        pitch: 1.2,
        volume: 0.8,
      ),
    );

    expect(harness.session.state.status, PlaybackStatus.ready);
    expect(harness.session.state.voiceFallbackApplied, isTrue);
    final configured = harness.engine.configurations.single;
    expect(configured.voiceId, isNull);
    expect(configured.locale, 'ko-KR');
    expect(configured.speechRate, 0.7);
    expect(configured.pitch, 1.2);
    expect(configured.volume, 0.8);
  });

  test('an installed configured voice is preserved', () async {
    final harness = _createHarness(
      installedVoices: const [
        InstalledVoice(id: 'voice.ko', name: 'Korean', locale: 'ko_KR'),
      ],
    );

    await harness.open(
      voiceConfiguration: const VoiceConfiguration(
        locale: 'ko-KR',
        voiceId: 'voice.ko',
      ),
    );

    expect(harness.session.state.voiceFallbackApplied, isFalse);
    expect(harness.engine.configurations.single.voiceId, 'voice.ko');
  });

  test('a network-required voice falls back to the locale default', () async {
    final harness = _createHarness(
      installedVoices: const [
        InstalledVoice(
          id: 'voice.network',
          name: 'Network Korean',
          locale: 'ko-KR',
          networkRequired: true,
        ),
      ],
    );

    await harness.open(
      voiceConfiguration: const VoiceConfiguration(
        locale: 'ko-KR',
        voiceId: 'voice.network',
        speechRate: 0.7,
        pitch: 1.2,
        volume: 0.8,
      ),
    );

    expect(harness.session.state.status, PlaybackStatus.ready);
    expect(harness.session.state.voiceFallbackApplied, isTrue);
    final configured = harness.engine.configurations.single;
    expect(configured.voiceId, isNull);
    expect(configured.locale, 'ko-KR');
    expect(configured.speechRate, 0.7);
    expect(configured.pitch, 1.2);
    expect(configured.volume, 0.8);
  });

  test(
    'a voice from another locale falls back to the requested locale',
    () async {
      final harness = _createHarness(
        installedVoices: const [
          InstalledVoice(id: 'voice.ko', name: 'Korean', locale: 'ko_KR'),
        ],
      );

      await harness.open(
        voiceConfiguration: const VoiceConfiguration(
          locale: 'en-US',
          voiceId: 'voice.ko',
        ),
      );

      expect(harness.session.state.status, PlaybackStatus.ready);
      expect(harness.session.state.voiceFallbackApplied, isTrue);
      final configured = harness.engine.configurations.single;
      expect(configured.voiceId, isNull);
      expect(configured.locale, 'en-US');
    },
  );

  test('an unexpected cancellation leaves the session paused', () async {
    final harness = _createHarness();
    await harness.open();
    await harness.session.play();

    harness.engine.emit(
      SpeechEngineEvent.cancelled(harness.engine.calls.single.id),
    );
    await _settleCallbacks();

    expect(harness.session.state.status, PlaybackStatus.paused);
    expect(harness.session.state.segmentIndex, 0);
  });
}

_Harness _createHarness({
  bool supportsRangeProgress = true,
  List<InstalledVoice> installedVoices = const [],
  List<Object> configureErrors = const [],
  List<Object> speakErrors = const [],
  List<Object?> stopErrors = const [],
  Object? disposeError,
}) {
  final engine = FakeSpeechEngine(
    installedVoices: installedVoices,
    configureErrors: configureErrors,
    speakErrors: speakErrors,
    stopErrors: stopErrors,
    disposeError: disposeError,
    capabilities: SpeechEngineCapabilities(
      supportsRangeProgress: supportsRangeProgress,
    ),
  );
  final progressStore = _FakePlaybackProgressStore();
  final session = PlaybackSession(
    engine: engine,
    progressStore: progressStore,
    clock: () => DateTime.utc(2026, 7, 16),
  );
  addTearDown(session.dispose);
  return _Harness(
    engine: engine,
    progressStore: progressStore,
    session: session,
  );
}

final class _Harness {
  const _Harness({
    required this.engine,
    required this.progressStore,
    required this.session,
  });

  final FakeSpeechEngine engine;
  final _FakePlaybackProgressStore progressStore;
  final PlaybackSession session;

  Future<void> open({
    String documentId = 'document-a',
    List<SpeechSegment>? segments,
    VoiceConfiguration? voiceConfiguration,
  }) {
    return session.open(
      documentId: documentId,
      segments: segments ?? [_segment('첫 번째 문장', 0), _segment('두 번째 문장', 1)],
      voiceConfiguration: voiceConfiguration,
    );
  }
}

final class _FakePlaybackProgressStore implements PlaybackProgressStore {
  final saved = <PlaybackProgress>[];
  Object? error;

  @override
  Future<void> save(PlaybackProgress progress) async {
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    saved.add(progress);
  }
}

SpeechSegment _segment(String text, int ordinal) {
  return SpeechSegment(
    id: 'segment-$ordinal',
    kind: SpeechSegmentKind.paragraph,
    text: text,
    sourceStart: ordinal * 10,
    sourceEnd: ordinal * 10 + text.length,
    ordinal: ordinal,
    pauseAfterMs: 0,
  );
}

Future<void> _settleCallbacks() => Future<void>.delayed(Duration.zero);
