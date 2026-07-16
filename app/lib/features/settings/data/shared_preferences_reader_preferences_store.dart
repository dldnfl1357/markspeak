import 'package:shared_preferences/shared_preferences.dart';

import '../../reader/domain/speech_segment.dart';
import '../domain/reader_preferences.dart';

final class SharedPreferencesReaderPreferencesStore
    implements ReaderPreferencesStore {
  SharedPreferencesReaderPreferencesStore({ReaderPreferenceValues? preferences})
    : _preferences = preferences ?? _SharedPreferencesAsyncValues();

  static const _localeKey = 'reader.locale';
  static const _voiceIdKey = 'reader.voice_id';
  static const _speechRateKey = 'reader.speech_rate';
  static const _pitchKey = 'reader.pitch';
  static const _codeBlockPolicyKey = 'reader.code_block_policy';

  final ReaderPreferenceValues _preferences;

  @override
  Future<ReaderPreferences> load() async {
    final storedLocale = (await _preferences.getString(_localeKey))?.trim();
    final storedVoiceId = (await _preferences.getString(_voiceIdKey))?.trim();
    final storedSpeechRate = await _preferences.getDouble(_speechRateKey);
    final storedPitch = await _preferences.getDouble(_pitchKey);
    final storedCodePolicy = await _preferences.getString(_codeBlockPolicyKey);

    return ReaderPreferences(
      locale: storedLocale == null || storedLocale.isEmpty
          ? ReaderPreferences.defaults.locale
          : storedLocale,
      voiceId: storedVoiceId == null || storedVoiceId.isEmpty
          ? null
          : storedVoiceId,
      speechRate: _bounded(
        storedSpeechRate,
        minimum: 0.1,
        maximum: 1,
        fallback: ReaderPreferences.defaults.speechRate,
      ),
      pitch: _bounded(
        storedPitch,
        minimum: 0.5,
        maximum: 2,
        fallback: ReaderPreferences.defaults.pitch,
      ),
      codeBlockPolicy: CodeBlockPolicy.values.firstWhere(
        (policy) => policy.name == storedCodePolicy,
        orElse: () => ReaderPreferences.defaults.codeBlockPolicy,
      ),
    );
  }

  @override
  Future<void> save(ReaderPreferences preferences) async {
    await _preferences.setString(_localeKey, preferences.locale);
    final voiceId = preferences.voiceId;
    if (voiceId == null) {
      await _preferences.remove(_voiceIdKey);
    } else {
      await _preferences.setString(_voiceIdKey, voiceId);
    }
    await _preferences.setDouble(_speechRateKey, preferences.speechRate);
    await _preferences.setDouble(_pitchKey, preferences.pitch);
    await _preferences.setString(
      _codeBlockPolicyKey,
      preferences.codeBlockPolicy.name,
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

  Future<void> setDouble(String key, double value);

  Future<void> remove(String key);
}

final class _SharedPreferencesAsyncValues implements ReaderPreferenceValues {
  _SharedPreferencesAsyncValues() : _preferences = SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<double?> getDouble(String key) => _preferences.getDouble(key);

  @override
  Future<String?> getString(String key) => _preferences.getString(key);

  @override
  Future<void> remove(String key) => _preferences.remove(key);

  @override
  Future<void> setDouble(String key, double value) =>
      _preferences.setDouble(key, value);

  @override
  Future<void> setString(String key, String value) =>
      _preferences.setString(key, value);
}
