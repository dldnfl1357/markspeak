import 'dart:async';

import 'package:markdown_voice/features/playback/domain/speech_engine.dart';

final class FakeSpeechEngine implements SpeechEngine {
  FakeSpeechEngine({
    List<InstalledVoice> installedVoices = const [],
    List<Object> configureErrors = const [],
    List<Object> speakErrors = const [],
    List<Object?> stopErrors = const [],
    this.disposeError,
    this.capabilities = const SpeechEngineCapabilities(
      supportsRangeProgress: true,
    ),
  }) : installedVoices = List.unmodifiable(installedVoices),
       configureErrors = List.of(configureErrors),
       speakErrors = List.of(speakErrors),
       stopErrors = List.of(stopErrors);

  final List<InstalledVoice> installedVoices;
  final List<Object> configureErrors;
  final List<Object> speakErrors;
  final List<Object?> stopErrors;
  final Object? disposeError;
  final SpeechEngineCapabilities capabilities;
  final calls = <SpeechUtterance>[];
  final configurations = <VoiceConfiguration>[];
  final _events = StreamController<SpeechEngineEvent>.broadcast(sync: true);

  int stopCalls = 0;
  bool isDisposed = false;

  @override
  Stream<SpeechEngineEvent> get events => _events.stream;

  @override
  Future<void> configure(VoiceConfiguration configuration) async {
    _ensureActive();
    configurations.add(configuration);
    if (configureErrors.isNotEmpty) {
      throw configureErrors.removeAt(0);
    }
  }

  @override
  Future<void> dispose() async {
    if (isDisposed) {
      return;
    }
    isDisposed = true;
    await _events.close();
    final error = disposeError;
    if (error != null) {
      throw error;
    }
  }

  void emit(SpeechEngineEvent event) {
    _ensureActive();
    _events.add(event);
  }

  void complete(String utteranceId) {
    emit(SpeechEngineEvent.completed(utteranceId));
  }

  void fail(String utteranceId, String code) {
    emit(SpeechEngineEvent.failed(utteranceId, code));
  }

  @override
  Future<SpeechEngineCapabilities> getCapabilities() async {
    _ensureActive();
    return capabilities;
  }

  @override
  Future<List<InstalledVoice>> getInstalledVoices() async {
    _ensureActive();
    return installedVoices;
  }

  @override
  Future<void> speak(SpeechUtterance utterance) async {
    _ensureActive();
    calls.add(utterance);
    if (speakErrors.isNotEmpty) {
      throw speakErrors.removeAt(0);
    }
  }

  @override
  Future<void> stop() async {
    _ensureActive();
    stopCalls++;
    if (stopErrors.isNotEmpty) {
      final error = stopErrors.removeAt(0);
      if (error != null) {
        throw error;
      }
    }
  }

  void _ensureActive() {
    if (isDisposed) {
      throw StateError('FakeSpeechEngine is disposed');
    }
  }
}
