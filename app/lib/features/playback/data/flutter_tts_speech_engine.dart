import 'dart:async';
import 'dart:io';

import 'package:flutter_tts/flutter_tts.dart';

import '../domain/speech_engine.dart';

final class FlutterTtsSpeechEngine implements SpeechEngine {
  FlutterTtsSpeechEngine({FlutterTts? plugin})
    : _plugin = plugin ?? FlutterTts() {
    _registerCallbacks();
  }

  final FlutterTts _plugin;
  final _events = StreamController<SpeechEngineEvent>.broadcast();
  final _pluginVoices = <String, _PluginVoice>{};
  final _terminalUtteranceIds = <String>{};

  String? _currentUtteranceId;
  bool _isDisposed = false;

  @override
  Stream<SpeechEngineEvent> get events => _events.stream;

  @override
  Future<void> configure(VoiceConfiguration configuration) async {
    _ensureActive();
    try {
      final voiceId = configuration.voiceId;
      _PluginVoice? selectedVoice;
      if (voiceId != null) {
        if (!_pluginVoices.containsKey(voiceId)) {
          await getInstalledVoices();
        }
        selectedVoice = _pluginVoices[voiceId];
        if (selectedVoice == null ||
            selectedVoice.voice.networkRequired ||
            _normalizedLocale(selectedVoice.voice.locale) !=
                _normalizedLocale(configuration.locale)) {
          throw const SpeechEngineException('voice_unavailable');
        }
      }

      _requirePluginSuccess(
        await _plugin.setLanguage(configuration.locale),
        code: 'voice_unavailable',
      );
      _requirePluginSuccess(
        await _plugin.setSpeechRate(configuration.speechRate),
        code: 'configuration_failed',
      );
      _requirePluginSuccess(
        await _plugin.setPitch(configuration.pitch),
        code: 'configuration_failed',
      );
      _requirePluginSuccess(
        await _plugin.setVolume(configuration.volume),
        code: 'configuration_failed',
      );

      if (selectedVoice != null) {
        _requirePluginSuccess(
          await _plugin.setVoice(selectedVoice.configuration),
          code: 'voice_unavailable',
        );
      }
    } on SpeechEngineException {
      rethrow;
    } catch (_) {
      throw const SpeechEngineException('configuration_failed');
    }
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    try {
      await stop();
    } finally {
      _isDisposed = true;
      _currentUtteranceId = null;
      await _events.close();
    }
  }

  @override
  Future<SpeechEngineCapabilities> getCapabilities() async {
    _ensureActive();
    int? maxInputLength;
    if (Platform.isAndroid) {
      try {
        maxInputLength = await _plugin.getMaxSpeechInputLength;
      } catch (_) {
        maxInputLength = null;
      }
    }

    // The plugin exposes progress callbacks, but their availability and stop
    // semantics vary by OS version and installed engine. Remain conservative
    // until a real-device probe can establish support for the current engine.
    return SpeechEngineCapabilities(
      supportsRangeProgress: false,
      maxInputLength: maxInputLength,
    );
  }

  @override
  Future<List<InstalledVoice>> getInstalledVoices() async {
    _ensureActive();
    try {
      final rawVoices = await _plugin.getVoices;
      if (rawVoices is! Iterable) {
        return const [];
      }

      _pluginVoices.clear();
      for (final rawVoice in rawVoices) {
        if (rawVoice is! Map) {
          continue;
        }
        if (_hasPluginFeature(rawVoice['features'], 'notInstalled')) {
          continue;
        }
        final name = rawVoice['name']?.toString().trim() ?? '';
        final locale = rawVoice['locale']?.toString().trim() ?? '';
        if (name.isEmpty || locale.isEmpty) {
          continue;
        }
        final identifier = rawVoice['identifier']?.toString().trim();
        final id = identifier == null || identifier.isEmpty
            ? '$locale::$name'
            : identifier;
        final configuration = identifier == null || identifier.isEmpty
            ? <String, String>{'name': name, 'locale': locale}
            : <String, String>{'identifier': identifier};
        final networkRequired = _readBoolean(rawVoice['network_required']);
        _pluginVoices[id] = _PluginVoice(
          voice: InstalledVoice(
            id: id,
            name: name,
            locale: locale,
            networkRequired: networkRequired,
          ),
          configuration: configuration,
        );
      }
      return List.unmodifiable(
        _pluginVoices.values.map((entry) => entry.voice),
      );
    } catch (_) {
      throw const SpeechEngineException('voices_unavailable');
    }
  }

  @override
  Future<void> speak(SpeechUtterance utterance) async {
    _ensureActive();
    if (_currentUtteranceId != null) {
      await stop();
    }

    _terminalUtteranceIds.remove(utterance.id);
    _currentUtteranceId = utterance.id;
    try {
      final result = await _plugin.speak(utterance.text);
      if (result == 0 || result == false) {
        _terminalize(SpeechEngineEvent.failed(utterance.id, 'speak_rejected'));
        throw const SpeechEngineException('speak_rejected');
      }
    } on SpeechEngineException {
      rethrow;
    } catch (_) {
      _terminalize(SpeechEngineEvent.failed(utterance.id, 'speak_failed'));
      throw const SpeechEngineException('speak_failed');
    }
  }

  @override
  Future<void> stop() async {
    if (_isDisposed) {
      return;
    }
    final utteranceId = _currentUtteranceId;
    try {
      _requirePluginSuccess(await _plugin.stop(), code: 'stop_failed');
    } catch (_) {
      if (utteranceId != null) {
        _terminalize(SpeechEngineEvent.failed(utteranceId, 'stop_failed'));
      }
      throw const SpeechEngineException('stop_failed');
    }
    if (utteranceId != null && !_terminalUtteranceIds.contains(utteranceId)) {
      _terminalize(SpeechEngineEvent.cancelled(utteranceId));
    }
  }

  void _registerCallbacks() {
    _plugin.setStartHandler(() {
      _emitForCurrent(SpeechEngineEvent.started);
    });
    _plugin.setProgressHandler((_, start, end, _) {
      final utteranceId = _currentUtteranceId;
      if (utteranceId == null ||
          _terminalUtteranceIds.contains(utteranceId) ||
          start < 0 ||
          end < start) {
        return;
      }
      _emit(SpeechEngineEvent.progress(utteranceId, start: start, end: end));
    });
    _plugin.setCompletionHandler(() {
      _terminalizeForCurrent(SpeechEngineEvent.completed);
    });
    _plugin.setCancelHandler(() {
      _terminalizeForCurrent(SpeechEngineEvent.cancelled);
    });
    _plugin.setErrorHandler((message) {
      _terminalizeForCurrent(
        (id) => SpeechEngineEvent.failed(id, _normalizePluginError(message)),
      );
    });
  }

  void _emitForCurrent(SpeechEngineEvent Function(String) createEvent) {
    final utteranceId = _currentUtteranceId;
    if (utteranceId == null || _terminalUtteranceIds.contains(utteranceId)) {
      return;
    }
    _emit(createEvent(utteranceId));
  }

  void _terminalizeForCurrent(SpeechEngineEvent Function(String) createEvent) {
    final utteranceId = _currentUtteranceId;
    if (utteranceId == null) {
      return;
    }
    _terminalize(createEvent(utteranceId));
  }

  void _terminalize(SpeechEngineEvent event) {
    if (_terminalUtteranceIds.contains(event.utteranceId)) {
      return;
    }
    _terminalUtteranceIds.add(event.utteranceId);
    if (_currentUtteranceId == event.utteranceId) {
      _currentUtteranceId = null;
    }
    _emit(event);
  }

  void _emit(SpeechEngineEvent event) {
    if (!_isDisposed && !_events.isClosed) {
      _events.add(event);
    }
  }

  void _ensureActive() {
    if (_isDisposed) {
      throw const SpeechEngineException('engine_disposed');
    }
  }

  static bool _readBoolean(Object? value) {
    final normalized = value?.toString().trim().toLowerCase();
    return value == true || normalized == 'true' || normalized == '1';
  }

  static String _normalizedLocale(String locale) {
    return locale.trim().replaceAll('_', '-').toLowerCase();
  }

  static bool _hasPluginFeature(Object? value, String feature) {
    return value
            ?.toString()
            .split('\t')
            .any((entry) => entry.trim() == feature) ??
        false;
  }

  static void _requirePluginSuccess(Object? result, {required String code}) {
    if (result == 0 || result == false) {
      throw SpeechEngineException(code);
    }
  }

  static String _normalizePluginError(Object? message) {
    final match = RegExp(
      r'^Error from TextToSpeech \(speak\) - (-?\d+)$',
    ).firstMatch(message?.toString().trim() ?? '');
    final errorCode = int.tryParse(match?.group(1) ?? '');
    return switch (errorCode) {
      -9 => 'voice_data_missing',
      -6 || -7 => 'speech_network_unavailable',
      -5 => 'speech_output_failed',
      -4 => 'speech_service_unavailable',
      -3 => 'speech_synthesis_failed',
      -8 => 'speech_request_invalid',
      _ => 'platform_speech_error',
    };
  }
}

final class _PluginVoice {
  const _PluginVoice({required this.voice, required this.configuration});

  final InstalledVoice voice;
  final Map<String, String> configuration;
}
