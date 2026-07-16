import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/reader/domain/speech_segment.dart';
import 'package:markdown_voice/features/settings/data/shared_preferences_reader_preferences_store.dart';
import 'package:markdown_voice/features/settings/domain/reader_preferences.dart';

void main() {
  test('round trips reader preferences and clears a removed voice', () async {
    final values = _MemoryPreferenceValues();
    final store = SharedPreferencesReaderPreferencesStore(preferences: values);
    const preferences = ReaderPreferences(
      locale: 'en-US',
      voiceId: 'voice.en.local',
      speechRate: 0.7,
      pitch: 1.2,
      codeBlockPolicy: CodeBlockPolicy.readAloud,
    );

    await store.save(preferences);
    final restored = await store.load();

    expect(restored.locale, 'en-US');
    expect(restored.voiceId, 'voice.en.local');
    expect(restored.speechRate, 0.7);
    expect(restored.pitch, 1.2);
    expect(restored.codeBlockPolicy, CodeBlockPolicy.readAloud);

    await store.save(preferences.copyWith(clearVoiceId: true));
    expect((await store.load()).voiceId, isNull);
  });

  test('invalid stored values fall back to safe defaults', () async {
    final values = _MemoryPreferenceValues({
      'reader.locale': '   ',
      'reader.voice_id': '   ',
      'reader.speech_rate': 4.0,
      'reader.pitch': double.nan,
      'reader.code_block_policy': 'unknown',
    });
    final restored = await SharedPreferencesReaderPreferencesStore(
      preferences: values,
    ).load();

    expect(restored.locale, ReaderPreferences.defaults.locale);
    expect(restored.voiceId, isNull);
    expect(restored.speechRate, ReaderPreferences.defaults.speechRate);
    expect(restored.pitch, ReaderPreferences.defaults.pitch);
    expect(
      restored.codeBlockPolicy,
      ReaderPreferences.defaults.codeBlockPolicy,
    );
  });
}

final class _MemoryPreferenceValues implements ReaderPreferenceValues {
  _MemoryPreferenceValues([Map<String, Object?> values = const {}])
    : _values = Map.of(values);

  final Map<String, Object?> _values;

  @override
  Future<double?> getDouble(String key) async => _values[key] as double?;

  @override
  Future<String?> getString(String key) async => _values[key] as String?;

  @override
  Future<void> remove(String key) async {
    _values.remove(key);
  }

  @override
  Future<void> setDouble(String key, double value) async {
    _values[key] = value;
  }

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }
}
