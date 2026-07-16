import 'dart:async';

import 'package:markdown_voice/features/playback/domain/speech_engine.dart';

final class FakeSpeechEngine implements SpeechEngine {
  FakeSpeechEngine({
    List<InstalledVoice> installedVoices = const [],
    List<Object> speakErrors = const [],
    this.capabilities = const SpeechEngineCapabilities(
      supportsRangeProgress: true,
    ),
  }) : installedVoices = List.unmodifiable(installedVoices),
       speakErrors = List.of(speakErrors);

  final List<InstalledVoice> installedVoices;
  final List<Object> speakErrors;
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
  }

  @override
  Future<void> dispose() async {
    if (isDisposed) {
      return;
    }
    isDisposed = true;
    await _events.close();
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
  }

  void _ensureActive() {
    if (isDisposed) {
      throw StateError('FakeSpeechEngine is disposed');
    }
  }
}
