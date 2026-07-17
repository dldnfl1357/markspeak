import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../reader/domain/speech_segment.dart';
import '../domain/reader_preferences.dart';

final class SharedPreferencesReaderPreferencesStore
    implements ReaderPreferencesStore {
  SharedPreferencesReaderPreferencesStore({ReaderPreferenceValues? preferences})
    : _preferences = preferences ?? _SharedPreferencesAsyncValues();

  static const _payloadKey = 'reader.preferences.v1';
  static const _payloadVersion = 1;
  static const _localeKey = 'reader.locale';
  static const _voiceIdKey = 'reader.voice_id';
  static const _speechRateKey = 'reader.speech_rate';
  static const _pitchKey = 'reader.pitch';
  static const _codeBlockPolicyKey = 'reader.code_block_policy';

  final ReaderPreferenceValues _preferences;

  @override
  Future<ReaderPreferences> load() async {
    final payload = await _preferences.getString(_payloadKey);
    if (payload != null) {
      return _decodePayload(payload);
    }
    return _loadLegacy();
  }

  Future<ReaderPreferences> _loadLegacy() async {
    final storedLocale = await _preferences.getString(_localeKey);
    final storedVoiceId = await _preferences.getString(_voiceIdKey);
    final storedSpeechRate = await _preferences.getDouble(_speechRateKey);
    final storedPitch = await _preferences.getDouble(_pitchKey);
    final storedCodePolicy = await _preferences.getString(_codeBlockPolicyKey);

    return _validatedPreferences(
      locale: storedLocale,
      voiceId: storedVoiceId,
      speechRate: storedSpeechRate,
      pitch: storedPitch,
      codeBlockPolicy: storedCodePolicy,
    );
  }

  @override
  Future<void> save(ReaderPreferences preferences) async {
    final payload = jsonEncode({
      'version': _payloadVersion,
      'locale': preferences.locale,
      'voice_id': preferences.voiceId,
      'speech_rate': preferences.speechRate,
      'pitch': preferences.pitch,
      'code_block_policy': preferences.codeBlockPolicy.name,
    });
    await _preferences.setString(_payloadKey, payload);
  }

  static ReaderPreferences _decodePayload(String payload) {
    Object? decoded;
    try {
      decoded = jsonDecode(payload);
    } on FormatException {
      return ReaderPreferences.defaults;
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['version'] != _payloadVersion) {
      return ReaderPreferences.defaults;
    }
    return _validatedPreferences(
      locale: decoded['locale'],
      voiceId: decoded['voice_id'],
      speechRate: decoded['speech_rate'],
      pitch: decoded['pitch'],
      codeBlockPolicy: decoded['code_block_policy'],
    );
  }

  static ReaderPreferences _validatedPreferences({
    required Object? locale,
    required Object? voiceId,
    required Object? speechRate,
    required Object? pitch,
    required Object? codeBlockPolicy,
  }) {
    final storedLocale = locale is String ? locale.trim() : null;
    final storedVoiceId = voiceId is String ? voiceId.trim() : null;
    return ReaderPreferences(
      locale: storedLocale == null || storedLocale.isEmpty
          ? ReaderPreferences.defaults.locale
          : storedLocale,
      voiceId: storedVoiceId == null || storedVoiceId.isEmpty
          ? null
          : storedVoiceId,
      speechRate: _bounded(
        speechRate is num ? speechRate.toDouble() : null,
        minimum: 0.1,
        maximum: 1,
        fallback: ReaderPreferences.defaults.speechRate,
      ),
      pitch: _bounded(
        pitch is num ? pitch.toDouble() : null,
        minimum: 0.5,
        maximum: 2,
        fallback: ReaderPreferences.defaults.pitch,
      ),
      codeBlockPolicy: CodeBlockPolicy.values.firstWhere(
        (policy) => policy.name == codeBlockPolicy,
        orElse: () => ReaderPreferences.defaults.codeBlockPolicy,
      ),
    );
  }

  static double _bounded(
    double? value, {
    required double minimum,
    required double maximum,
    required double fallback,
  }) {
    if (value == null ||
        !value.isFinite ||
        value < minimum ||
        value > maximum) {
      return fallback;
    }
    return value;
  }
}

abstract interface class ReaderPreferenceValues {
  Future<String?> getString(String key);

  Future<double?> getDouble(String key);

  Future<void> setString(String key, String value);
}

final class _SharedPreferencesAsyncValues implements ReaderPreferenceValues {
  _SharedPreferencesAsyncValues() : _preferences = SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<double?> getDouble(String key) => _preferences.getDouble(key);

  @override
  Future<String?> getString(String key) => _preferences.getString(key);

  @override
  Future<void> setString(String key, String value) =>
      _preferences.setString(key, value);
}
