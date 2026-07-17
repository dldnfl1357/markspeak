import 'dart:async';
import 'dart:math' as math;

import '../../reader/domain/speech_segment.dart';
import '../domain/playback_progress.dart';
import '../domain/playback_state.dart';
import '../domain/speech_engine.dart';

final class PlaybackSession {
  factory PlaybackSession({
    required SpeechEngine engine,
    required PlaybackProgressStore progressStore,
    DateTime Function()? clock,
  }) {
    return PlaybackSession._(engine, progressStore, clock ?? DateTime.now);
  }

  PlaybackSession._(this._engine, this._progressStore, this._clock) {
    _engineSubscription = _engine.events.listen(_enqueueEngineEvent);
  }

  final SpeechEngine _engine;
  final PlaybackProgressStore _progressStore;
  final DateTime Function() _clock;
  final _executor = _SerialExecutor();
  final _states = StreamController<PlaybackState>.broadcast(sync: true);

  late final StreamSubscription<SpeechEngineEvent> _engineSubscription;
  PlaybackState _state = const PlaybackState.idle();
  List<SpeechSegment> _segments = const [];
  SpeechEngineCapabilities _capabilities = const SpeechEngineCapabilities(
    supportsRangeProgress: false,
  );
  _ActiveUtterance? _activeUtterance;
  String? _documentId;
  int _generation = 0;
  int _utteranceSequence = 0;
  int _resumeOffset = 0;
  bool _disposed = false;

  PlaybackState get state => _state;

  Stream<PlaybackState> get states => _states.stream;

  Future<void> open({
    required String documentId,
    required List<SpeechSegment> segments,
    VoiceConfiguration? voiceConfiguration,
    int initialSegmentIndex = 0,
  }) => _executor.run(() async {
    _ensureActive();
    _validateOpenArguments(
      documentId: documentId,
      segments: segments,
      initialSegmentIndex: initialSegmentIndex,
    );

    _generation++;
    _activeUtterance = null;
    _resumeOffset = 0;
    _setState(
      status: PlaybackStatus.loading,
      documentId: documentId,
      segmentIndex: initialSegmentIndex,
      segmentCount: segments.length,
      segmentOffset: 0,
      isPrepared: false,
      voiceFallbackApplied: false,
    );

    try {
      await _engine.stop();
    } catch (error) {
      _documentId = documentId;
      _segments = const [];
      _setState(
        status: PlaybackStatus.error,
        documentId: documentId,
        segmentIndex: 0,
        segmentCount: 0,
        segmentOffset: 0,
        isPrepared: false,
        voiceFallbackApplied: false,
        errorCode: _errorCode(error, fallback: 'stop_failed'),
      );
      return;
    }

    _documentId = documentId;
    _segments = List.unmodifiable(segments);
    _capabilities = await _probeCapabilities();

    var voiceFallbackApplied = false;
    if (voiceConfiguration != null) {
      var effectiveConfiguration = voiceConfiguration;
      if (voiceConfiguration.voiceId != null) {
        final voiceUsable = await _isVoiceUsable(
          voiceConfiguration.voiceId!,
          voiceConfiguration.locale,
        );
        if (!voiceUsable) {
          voiceFallbackApplied = true;
          effectiveConfiguration = VoiceConfiguration(
            locale: voiceConfiguration.locale,
            speechRate: voiceConfiguration.speechRate,
            pitch: voiceConfiguration.pitch,
            volume: voiceConfiguration.volume,
          );
        }
      }

      try {
        await _engine.configure(effectiveConfiguration);
      } catch (error) {
        _setState(
          status: PlaybackStatus.error,
          segmentIndex: initialSegmentIndex,
          segmentOffset: 0,
          isPrepared: false,
          voiceFallbackApplied: voiceFallbackApplied,
          errorCode: _errorCode(error, fallback: 'configuration_failed'),
        );
        return;
      }
    }

    _setState(
      status: PlaybackStatus.ready,
      segmentIndex: initialSegmentIndex,
      segmentOffset: 0,
      isPrepared: true,
      voiceFallbackApplied: voiceFallbackApplied,
    );
  });

  Future<void> play() => _executor.run(() async {
    _ensureActive();
    if (!_state.isPrepared ||
        _segments.isEmpty ||
        _state.status == PlaybackStatus.idle ||
        _state.status == PlaybackStatus.loading ||
        _state.status == PlaybackStatus.playing) {
      return;
    }

    if (_state.status == PlaybackStatus.completed) {
      _resumeOffset = 0;
      _setState(
        status: PlaybackStatus.ready,
        segmentIndex: 0,
        segmentOffset: 0,
      );
    }

    final offset = _state.status == PlaybackStatus.paused ? _resumeOffset : 0;
    await _startCurrentSegment(requestedOffset: offset);
  });

  Future<void> pause() => _executor.run(() async {
    _ensureActive();
    await _pauseIfPlaying();
  });

  Future<void> handleLifecycle(PlaybackLifecycle lifecycle) =>
      _executor.run(() async {
        _ensureActive();
        if (lifecycle == PlaybackLifecycle.foreground) {
          return;
        }
        await _pauseIfPlaying();
      });

  Future<void> _pauseIfPlaying() async {
    if (_state.status != PlaybackStatus.playing || _activeUtterance == null) {
      return;
    }

    _resumeOffset = _capabilities.supportsRangeProgress
        ? _state.segmentOffset
        : 0;
    _generation++;
    _activeUtterance = null;
    try {
      await _engine.stop();
    } catch (error) {
      _setState(
        status: PlaybackStatus.error,
        segmentOffset: _resumeOffset,
        isPrepared: false,
        errorCode: _errorCode(error, fallback: 'stop_failed'),
      );
      return;
    }

    _setState(status: PlaybackStatus.paused, segmentOffset: _resumeOffset);
  }

  Future<void> resume() => _executor.run(() async {
    _ensureActive();
    if (!_state.isPrepared ||
        _state.status != PlaybackStatus.paused ||
        _segments.isEmpty) {
      return;
    }
    await _startCurrentSegment(requestedOffset: _resumeOffset);
  });

  Future<void> stop() => _executor.run(() async {
    _ensureActive();
    if (_state.status != PlaybackStatus.playing &&
        _state.status != PlaybackStatus.paused) {
      return;
    }

    _generation++;
    _activeUtterance = null;
    _resumeOffset = 0;
    try {
      await _engine.stop();
    } catch (error) {
      _setState(
        status: PlaybackStatus.error,
        segmentOffset: 0,
        isPrepared: false,
        errorCode: _errorCode(error, fallback: 'stop_failed'),
      );
      return;
    }

    _setState(status: PlaybackStatus.ready, segmentOffset: 0);
  });

  Future<void> next() => _executor.run(() async {
    _ensureActive();
    if (!_state.isPrepared ||
        _segments.isEmpty ||
        _state.status == PlaybackStatus.loading) {
      return;
    }
    final target = _state.segmentIndex + 1;
    if (target >= _segments.length) {
      return;
    }
    await _moveTo(target);
  });

  Future<void> previous() => _executor.run(() async {
    _ensureActive();
    if (!_state.isPrepared ||
        _segments.isEmpty ||
        _state.status == PlaybackStatus.loading) {
      return;
    }
    final target = math.max(0, _state.segmentIndex - 1);
    if (target == _state.segmentIndex &&
        _state.status != PlaybackStatus.playing &&
        _state.status != PlaybackStatus.paused) {
      return;
    }
    await _moveTo(target);
  });

  Future<void> dispose() => _executor.run(() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _generation++;
    _activeUtterance = null;
    try {
      await _engineSubscription.cancel();
    } catch (_) {
      // Continue releasing the engine and state stream independently.
    }
    try {
      await _engine.stop();
    } catch (_) {
      // Disposal still owns cleanup when the platform stop call fails.
    }
    try {
      await _engine.dispose();
    } catch (_) {
      // State listeners must still close when the platform cleanup fails.
    } finally {
      await _states.close();
    }
  });

  Future<void> _moveTo(int targetIndex) async {
    final previousStatus = _state.status;
    final shouldRestart = previousStatus == PlaybackStatus.playing;

    if (previousStatus == PlaybackStatus.playing) {
      _generation++;
      _activeUtterance = null;
      try {
        await _engine.stop();
      } catch (error) {
        _setState(
          status: PlaybackStatus.error,
          isPrepared: false,
          errorCode: _errorCode(error, fallback: 'stop_failed'),
        );
        return;
      }
    } else {
      _generation++;
      _activeUtterance = null;
    }

    _resumeOffset = 0;
    final restingStatus = previousStatus == PlaybackStatus.paused
        ? PlaybackStatus.paused
        : PlaybackStatus.ready;
    _setState(
      status: restingStatus,
      segmentIndex: targetIndex,
      segmentOffset: 0,
    );
    if (shouldRestart) {
      await _startCurrentSegment(requestedOffset: 0);
    }
  }

  Future<void> _startCurrentSegment({
    required int requestedOffset,
    int attempt = 0,
  }) async {
    if (!_state.isPrepared) {
      return;
    }
    if (_segments.isEmpty) {
      _setState(status: PlaybackStatus.ready, segmentOffset: 0);
      return;
    }

    final segment = _segments[_state.segmentIndex];
    final baseOffset = _normalizedOffset(segment.text, requestedOffset);
    final utterance = SpeechUtterance(
      id: 'playback-$_generation-${++_utteranceSequence}',
      text: segment.text.substring(baseOffset),
    );
    final active = _ActiveUtterance(
      id: utterance.id,
      generation: _generation,
      segmentIndex: _state.segmentIndex,
      baseOffset: baseOffset,
      attempt: attempt,
    );
    _activeUtterance = active;
    _resumeOffset = baseOffset;
    _setState(status: PlaybackStatus.playing, segmentOffset: baseOffset);

    try {
      await _engine.speak(utterance);
    } catch (error) {
      if (_isCurrent(active)) {
        await _retryOrFail(
          active,
          _errorCode(error, fallback: 'speech_failed'),
        );
      }
    }
  }

  void _enqueueEngineEvent(SpeechEngineEvent event) {
    unawaited(_processEngineEvent(event));
  }

  Future<void> _processEngineEvent(SpeechEngineEvent event) async {
    try {
      await _executor.run(() => _handleEngineEvent(event));
    } catch (_) {
      // Platform callbacks must never create unhandled asynchronous failures.
    }
  }

  Future<void> _handleEngineEvent(SpeechEngineEvent event) async {
    if (_disposed) {
      return;
    }
    final active = _activeUtterance;
    if (active == null ||
        active.id != event.utteranceId ||
        active.generation != _generation) {
      return;
    }

    switch (event) {
      case SpeechStartedEvent():
        return;
      case SpeechProgressEvent(:final start, :final end):
        if (!_capabilities.supportsRangeProgress || start < 0 || end < start) {
          return;
        }
        final segmentLength = _segments[active.segmentIndex].text.length;
        final offset = math.min(segmentLength, active.baseOffset + start);
        _resumeOffset = offset;
        _setState(status: PlaybackStatus.playing, segmentOffset: offset);
      case SpeechCompletedEvent():
        await _completeSegment(active);
      case SpeechCancelledEvent():
        _activeUtterance = null;
        _resumeOffset = _capabilities.supportsRangeProgress
            ? _state.segmentOffset
            : 0;
        _setState(status: PlaybackStatus.paused, segmentOffset: _resumeOffset);
      case SpeechFailedEvent(:final code):
        await _retryOrFail(active, _sanitizeErrorCode(code));
    }
  }

  Future<void> _completeSegment(_ActiveUtterance active) async {
    if (!_isCurrent(active)) {
      return;
    }
    final documentId = _documentId;
    if (documentId == null) {
      return;
    }

    _activeUtterance = null;
    _resumeOffset = 0;
    final isLast = active.segmentIndex == _segments.length - 1;
    final savedIndex = isLast ? active.segmentIndex : active.segmentIndex + 1;
    try {
      await _progressStore.save(
        PlaybackProgress(
          documentId: documentId,
          segmentIndex: savedIndex,
          segmentOffset: 0,
          completed: isLast,
          updatedAt: _clock(),
        ),
      );
    } catch (_) {
      _setState(
        status: PlaybackStatus.error,
        segmentIndex: active.segmentIndex,
        segmentOffset: 0,
        errorCode: 'progress_save_failed',
      );
      return;
    }

    if (isLast) {
      _setState(
        status: PlaybackStatus.completed,
        segmentIndex: active.segmentIndex,
        segmentOffset: _segments[active.segmentIndex].text.length,
      );
      return;
    }

    _setState(
      status: PlaybackStatus.playing,
      segmentIndex: active.segmentIndex + 1,
      segmentOffset: 0,
    );
    await _startCurrentSegment(requestedOffset: 0);
  }

  Future<void> _retryOrFail(_ActiveUtterance active, String errorCode) async {
    if (!_isCurrent(active)) {
      return;
    }
    _activeUtterance = null;
    if (active.attempt == 0) {
      await _startCurrentSegment(
        requestedOffset: active.baseOffset,
        attempt: 1,
      );
      return;
    }

    _setState(
      status: PlaybackStatus.error,
      segmentIndex: active.segmentIndex,
      segmentOffset: active.baseOffset,
      errorCode: errorCode,
    );
  }

  Future<SpeechEngineCapabilities> _probeCapabilities() async {
    try {
      return await _engine.getCapabilities();
    } catch (_) {
      return const SpeechEngineCapabilities(supportsRangeProgress: false);
    }
  }

  Future<bool> _isVoiceUsable(String voiceId, String locale) async {
    try {
      final voices = await _engine.getInstalledVoices();
      return voices.any(
        (voice) =>
            voice.id == voiceId &&
            !voice.networkRequired &&
            _normalizedLocale(voice.locale) == _normalizedLocale(locale),
      );
    } catch (_) {
      return false;
    }
  }

  static String _normalizedLocale(String locale) {
    return locale.trim().replaceAll('_', '-').toLowerCase();
  }

  int _normalizedOffset(String text, int requestedOffset) {
    if (!_capabilities.supportsRangeProgress ||
        requestedOffset <= 0 ||
        requestedOffset >= text.length) {
      return 0;
    }
    return requestedOffset;
  }

  bool _isCurrent(_ActiveUtterance utterance) {
    return identical(_activeUtterance, utterance) &&
        utterance.generation == _generation &&
        utterance.segmentIndex == _state.segmentIndex;
  }

  void _setState({
    required PlaybackStatus status,
    String? documentId,
    int? segmentIndex,
    int? segmentCount,
    int? segmentOffset,
    bool? isPrepared,
    bool? voiceFallbackApplied,
    String? errorCode,
  }) {
    _state = PlaybackState(
      status: status,
      documentId: documentId ?? _state.documentId,
      segmentIndex: segmentIndex ?? _state.segmentIndex,
      segmentCount: segmentCount ?? _state.segmentCount,
      segmentOffset: segmentOffset ?? _state.segmentOffset,
      generation: _generation,
      isPrepared: isPrepared ?? _state.isPrepared,
      voiceFallbackApplied: voiceFallbackApplied ?? _state.voiceFallbackApplied,
      errorCode: errorCode,
    );
    if (!_states.isClosed) {
      _states.add(_state);
    }
  }

  void _validateOpenArguments({
    required String documentId,
    required List<SpeechSegment> segments,
    required int initialSegmentIndex,
  }) {
    if (documentId.trim().isEmpty) {
      throw ArgumentError.value(documentId, 'documentId', 'must not be empty');
    }
    final validIndex = segments.isEmpty
        ? initialSegmentIndex == 0
        : initialSegmentIndex >= 0 && initialSegmentIndex < segments.length;
    if (!validIndex) {
      throw RangeError.range(
        initialSegmentIndex,
        0,
        math.max(0, segments.length - 1),
        'initialSegmentIndex',
      );
    }
  }

  void _ensureActive() {
    if (_disposed) {
      throw StateError('PlaybackSession is disposed');
    }
  }

  static String _errorCode(Object error, {required String fallback}) {
    if (error case SpeechEngineException(:final code)) {
      return _sanitizeErrorCode(code, fallback: fallback);
    }
    return fallback;
  }

  static String _sanitizeErrorCode(
    String code, {
    String fallback = 'speech_failed',
  }) {
    final normalized = code.trim().toLowerCase();
    if (RegExp(r'^[a-z0-9_]{1,64}$').hasMatch(normalized)) {
      return normalized;
    }
    return fallback;
  }
}

final class _ActiveUtterance {
  const _ActiveUtterance({
    required this.id,
    required this.generation,
    required this.segmentIndex,
    required this.baseOffset,
    required this.attempt,
  });

  final String id;
  final int generation;
  final int segmentIndex;
  final int baseOffset;
  final int attempt;
}

final class _SerialExecutor {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(FutureOr<T> Function() action) {
    final operation = _tail.then((_) => action());
    _tail = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }
}
