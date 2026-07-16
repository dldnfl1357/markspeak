import 'dart:async';

abstract interface class SpeechEngine {
  Stream<SpeechEngineEvent> get events;

  Future<List<InstalledVoice>> getInstalledVoices();

  Future<SpeechEngineCapabilities> getCapabilities();

  Future<void> configure(VoiceConfiguration configuration);

  Future<void> speak(SpeechUtterance utterance);

  Future<void> stop();

  Future<void> dispose();
}

final class InstalledVoice {
  const InstalledVoice({
    required this.id,
    required this.name,
    required this.locale,
    this.networkRequired = false,
  });

  final String id;
  final String name;
  final String locale;
  final bool networkRequired;
}

final class SpeechEngineCapabilities {
  const SpeechEngineCapabilities({
    required this.supportsRangeProgress,
    this.maxInputLength,
  });

  final bool supportsRangeProgress;
  final int? maxInputLength;
}

final class VoiceConfiguration {
  const VoiceConfiguration({
    required this.locale,
    this.voiceId,
    this.speechRate = 0.5,
    this.pitch = 1,
    this.volume = 1,
  }) : assert(speechRate >= 0.1 && speechRate <= 1),
       assert(pitch >= 0.5 && pitch <= 2),
       assert(volume >= 0 && volume <= 1);

  final String locale;
  final String? voiceId;
  final double speechRate;
  final double pitch;
  final double volume;
}

final class SpeechUtterance {
  const SpeechUtterance({required this.id, required this.text})
    : assert(id != ''),
      assert(text != '');

  final String id;
  final String text;
}

enum SpeechEngineEventKind { started, progress, completed, cancelled, failed }

sealed class SpeechEngineEvent {
  const SpeechEngineEvent(this.utteranceId);

  final String utteranceId;

  SpeechEngineEventKind get kind;

  static SpeechEngineEvent started(String utteranceId) =>
      SpeechStartedEvent(utteranceId);

  static SpeechEngineEvent progress(
    String utteranceId, {
    required int start,
    required int end,
  }) => SpeechProgressEvent(utteranceId, start: start, end: end);

  static SpeechEngineEvent completed(String utteranceId) =>
      SpeechCompletedEvent(utteranceId);

  static SpeechEngineEvent cancelled(String utteranceId) =>
      SpeechCancelledEvent(utteranceId);

  static SpeechEngineEvent failed(String utteranceId, String code) =>
      SpeechFailedEvent(utteranceId, code);
}

final class SpeechStartedEvent extends SpeechEngineEvent {
  const SpeechStartedEvent(super.utteranceId);

  @override
  SpeechEngineEventKind get kind => SpeechEngineEventKind.started;
}

final class SpeechProgressEvent extends SpeechEngineEvent {
  const SpeechProgressEvent(
    super.utteranceId, {
    required this.start,
    required this.end,
  });

  final int start;
  final int end;

  @override
  SpeechEngineEventKind get kind => SpeechEngineEventKind.progress;
}

final class SpeechCompletedEvent extends SpeechEngineEvent {
  const SpeechCompletedEvent(super.utteranceId);

  @override
  SpeechEngineEventKind get kind => SpeechEngineEventKind.completed;
}

final class SpeechCancelledEvent extends SpeechEngineEvent {
  const SpeechCancelledEvent(super.utteranceId);

  @override
  SpeechEngineEventKind get kind => SpeechEngineEventKind.cancelled;
}

final class SpeechFailedEvent extends SpeechEngineEvent {
  const SpeechFailedEvent(super.utteranceId, this.code);

  final String code;

  @override
  SpeechEngineEventKind get kind => SpeechEngineEventKind.failed;
}

final class SpeechEngineException implements Exception {
  const SpeechEngineException(this.code);

  final String code;

  @override
  String toString() => 'SpeechEngineException($code)';
}
