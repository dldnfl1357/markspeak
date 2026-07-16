import '../../playback/domain/speech_engine.dart';
import '../../reader/domain/speech_segment.dart';

final class ReaderPreferences {
  const ReaderPreferences({
    this.locale = 'ko-KR',
    this.voiceId,
    this.speechRate = 0.5,
    this.pitch = 1,
    this.codeBlockPolicy = CodeBlockPolicy.skip,
  }) : assert(locale != ''),
       assert(voiceId == null || voiceId != ''),
       assert(speechRate >= 0.1 && speechRate <= 1),
       assert(pitch >= 0.5 && pitch <= 2);

  static const defaults = ReaderPreferences();

  final String locale;
  final String? voiceId;
  final double speechRate;
  final double pitch;
  final CodeBlockPolicy codeBlockPolicy;

  VoiceConfiguration toVoiceConfiguration() {
    return VoiceConfiguration(
      locale: locale,
      voiceId: voiceId,
      speechRate: speechRate,
      pitch: pitch,
    );
  }

  ReaderPreferences copyWith({
    String? locale,
    String? voiceId,
    bool clearVoiceId = false,
    double? speechRate,
    double? pitch,
    CodeBlockPolicy? codeBlockPolicy,
  }) {
    return ReaderPreferences(
      locale: locale ?? this.locale,
      voiceId: clearVoiceId ? null : voiceId ?? this.voiceId,
      speechRate: speechRate ?? this.speechRate,
      pitch: pitch ?? this.pitch,
      codeBlockPolicy: codeBlockPolicy ?? this.codeBlockPolicy,
    );
  }
}

abstract interface class ReaderPreferencesStore {
  Future<ReaderPreferences> load();

  Future<void> save(ReaderPreferences preferences);
}
