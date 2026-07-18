import 'dart:async';
import 'dart:collection';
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

  // flutter_tts omits native utterance IDs from terminal callbacks. Keep
  // terminalized stop slots until their native callback drains so it cannot be
  // attributed to the next utterance.
  final _pluginUtterances = ListQueue<_PluginUtterance>();

  _PluginUtterance? _currentUtterance;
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
      _currentUtterance = null;
      _pluginUtterances.clear();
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
    if (_currentUtterance != null) {
      await stop();
    }

    final pluginUtterance = _PluginUtterance(utterance.id);
    _pluginUtterances.addLast(pluginUtterance);
    _currentUtterance = pluginUtterance;
    try {
      final result = await _plugin.speak(utterance.text);
      if (result == 0 || result == false) {
        _pluginUtterances.remove(pluginUtterance);
        _terminalize(
          pluginUtterance,
          SpeechEngineEvent.failed(utterance.id, 'speak_rejected'),
        );
        throw const SpeechEngineException('speak_rejected');
      }
    } on SpeechEngineException {
      rethrow;
    } catch (_) {
      _pluginUtterances.remove(pluginUtterance);
      _terminalize(
        pluginUtterance,
        SpeechEngineEvent.failed(utterance.id, 'speak_failed'),
      );
      throw const SpeechEngineException('speak_failed');
    }
  }

  @override
  Future<void> stop() async {
    if (_isDisposed) {
      return;
    }
    final utterance = _currentUtterance;
    try {
      _requirePluginSuccess(await _plugin.stop(), code: 'stop_failed');
    } catch (_) {
      if (utterance != null) {
        _terminalize(
          utterance,
          SpeechEngineEvent.failed(utterance.id, 'stop_failed'),
        );
        // A failed native stop may never produce its terminal callback. Do
        // not leave the tombstone at the head of the FIFO callback queue.
        _pluginUtterances.remove(utterance);
      }
      throw const SpeechEngineException('stop_failed');
    }
    if (utterance != null) {
      _terminalize(utterance, SpeechEngineEvent.cancelled(utterance.id));
    }
  }

  void _registerCallbacks() {
    _plugin.setStartHandler(() {
      _emitForNextPluginUtterance(SpeechEngineEvent.started);
    });
    _plugin.setProgressHandler((_, start, end, _) {
      final utterance = _nextPluginUtterance;
      if (utterance == null ||
          utterance.terminalized ||
          start < 0 ||
          end < start) {
        return;
      }
      _emit(SpeechEngineEvent.progress(utterance.id, start: start, end: end));
    });
    _plugin.setCompletionHandler(() {
      _terminalizeNextPluginUtterance(SpeechEngineEvent.completed);
    });
    _plugin.setCancelHandler(() {
      _terminalizeNextPluginUtterance(SpeechEngineEvent.cancelled);
    });
    _plugin.setErrorHandler((message) {
      _terminalizeNextPluginUtterance(
        (id) => SpeechEngineEvent.failed(id, _normalizePluginError(message)),
      );
    });
  }

  _PluginUtterance? get _nextPluginUtterance =>
      _pluginUtterances.isEmpty ? null : _pluginUtterances.first;

  void _emitForNextPluginUtterance(
    SpeechEngineEvent Function(String) createEvent,
  ) {
    final utterance = _nextPluginUtterance;
    if (utterance == null || utterance.terminalized) {
      return;
    }
    _emit(createEvent(utterance.id));
  }

  void _terminalizeNextPluginUtterance(
    SpeechEngineEvent Function(String) createEvent,
  ) {
    if (_pluginUtterances.isEmpty) {
      return;
    }
    final utterance = _pluginUtterances.removeFirst();
    _terminalize(utterance, createEvent(utterance.id));
  }

  void _terminalize(_PluginUtterance utterance, SpeechEngineEvent event) {
    if (utterance.terminalized) {
      return;
    }
    utterance.terminalized = true;
    if (identical(_currentUtterance, utterance)) {
      _currentUtterance = null;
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

final class _PluginUtterance {
  _PluginUtterance(this.id);

  final String id;
  bool terminalized = false;
}
