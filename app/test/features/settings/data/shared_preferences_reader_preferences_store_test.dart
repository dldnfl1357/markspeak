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

  test('loads legacy multi-key preferences when no payload exists', () async {
    final values = _MemoryPreferenceValues({
      'reader.locale': ' en-US ',
      'reader.voice_id': ' voice.en.legacy ',
      'reader.speech_rate': 0.7,
      'reader.pitch': 1.2,
      'reader.code_block_policy': 'readAloud',
    });

    final restored = await SharedPreferencesReaderPreferencesStore(
      preferences: values,
    ).load();

    expect(restored.locale, 'en-US');
    expect(restored.voiceId, 'voice.en.legacy');
    expect(restored.speechRate, 0.7);
    expect(restored.pitch, 1.2);
    expect(restored.codeBlockPolicy, CodeBlockPolicy.readAloud);
  });

  test('a corrupt payload does not resurrect stale legacy values', () async {
    final values = _MemoryPreferenceValues({
      'reader.preferences.v1': '{invalid',
      'reader.locale': 'en-US',
      'reader.voice_id': 'stale.voice',
      'reader.speech_rate': 0.7,
      'reader.pitch': 1.2,
      'reader.code_block_policy': 'readAloud',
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

  test('an unsupported payload version falls back to defaults', () async {
    final values = _MemoryPreferenceValues({
      'reader.preferences.v1': '{"version":2,"locale":"en-US"}',
      'reader.locale': 'en-US',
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

  test('save commits every field with one backend mutation', () async {
    final values = _MemoryPreferenceValues()..maximumSuccessfulMutations = 1;
    final store = SharedPreferencesReaderPreferencesStore(preferences: values);
    const preferences = ReaderPreferences(
      locale: 'en-US',
      voiceId: 'voice.en.local',
      speechRate: 0.7,
      pitch: 1.2,
      codeBlockPolicy: CodeBlockPolicy.readAloud,
    );

    await store.save(preferences);

    expect(values.mutationCalls, 1);
    final restored = await store.load();
    expect(restored.locale, preferences.locale);
    expect(restored.voiceId, preferences.voiceId);
    expect(restored.speechRate, preferences.speechRate);
    expect(restored.pitch, preferences.pitch);
    expect(restored.codeBlockPolicy, preferences.codeBlockPolicy);
  });
}

final class _MemoryPreferenceValues implements ReaderPreferenceValues {
  _MemoryPreferenceValues([Map<String, Object?> values = const {}])
    : _values = Map.of(values);

  final Map<String, Object?> _values;
  int? maximumSuccessfulMutations;
  int mutationCalls = 0;

  @override
  Future<double?> getDouble(String key) async => _values[key] as double?;

  @override
  Future<String?> getString(String key) async => _values[key] as String?;

  @override
  Future<void> setString(String key, String value) async {
    _beforeMutation();
    _values[key] = value;
  }

  void _beforeMutation() {
    mutationCalls++;
    final maximum = maximumSuccessfulMutations;
    if (maximum != null && mutationCalls > maximum) {
      throw StateError('simulated partial write');
    }
  }
}
