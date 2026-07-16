import '../../documents/domain/document.dart';
import '../../playback/domain/playback_state.dart';
import '../../playback/domain/speech_engine.dart';
import '../../settings/domain/reader_preferences.dart';
import '../domain/speech_segment.dart';

const _unchanged = Object();

final class ReaderViewState {
  const ReaderViewState({
    required this.openedDocument,
    required this.segments,
    required this.playback,
    required this.preferences,
    required this.voices,
    required this.voicesLoadFailed,
    this.isApplyingSettings = false,
    this.settingsErrorCode,
  });

  final OpenedDocument openedDocument;
  final List<SpeechSegment> segments;
  final PlaybackState playback;
  final ReaderPreferences preferences;
  final List<InstalledVoice> voices;
  final bool voicesLoadFailed;
  final bool isApplyingSettings;
  final String? settingsErrorCode;

  SpeechSegment? get currentSegment {
    if (segments.isEmpty || playback.segmentIndex >= segments.length) {
      return null;
    }
    return segments[playback.segmentIndex];
  }

  double get overallProgress {
    if (segments.isEmpty) {
      return 0;
    }
    if (playback.status == PlaybackStatus.completed) {
      return 1;
    }
    final segment = currentSegment;
    final segmentFraction = segment == null || segment.text.isEmpty
        ? 0.0
        : (playback.segmentOffset / segment.text.length).clamp(0.0, 1.0);
    return ((playback.segmentIndex + segmentFraction) / segments.length).clamp(
      0.0,
      1.0,
    );
  }

  ReaderViewState copyWith({
    List<SpeechSegment>? segments,
    PlaybackState? playback,
    ReaderPreferences? preferences,
    List<InstalledVoice>? voices,
    bool? voicesLoadFailed,
    bool? isApplyingSettings,
    Object? settingsErrorCode = _unchanged,
  }) {
    return ReaderViewState(
      openedDocument: openedDocument,
      segments: segments ?? this.segments,
      playback: playback ?? this.playback,
      preferences: preferences ?? this.preferences,
      voices: voices ?? this.voices,
      voicesLoadFailed: voicesLoadFailed ?? this.voicesLoadFailed,
      isApplyingSettings: isApplyingSettings ?? this.isApplyingSettings,
      settingsErrorCode: identical(settingsErrorCode, _unchanged)
          ? this.settingsErrorCode
          : settingsErrorCode as String?,
    );
  }
}
