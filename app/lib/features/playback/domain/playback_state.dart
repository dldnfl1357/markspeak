enum PlaybackStatus { idle, loading, ready, playing, paused, completed, error }

enum PlaybackLifecycle { foreground, inactive, background, detached }

final class PlaybackState {
  const PlaybackState({
    required this.status,
    required this.documentId,
    required this.segmentIndex,
    required this.segmentCount,
    required this.segmentOffset,
    required this.generation,
    required this.isPrepared,
    required this.voiceFallbackApplied,
    this.errorCode,
  }) : assert(segmentCount >= 0),
       assert(segmentIndex >= 0),
       assert(
         (segmentCount == 0 && segmentIndex == 0) ||
             (segmentCount > 0 && segmentIndex < segmentCount),
       ),
       assert(segmentOffset >= 0),
       assert(generation >= 0),
       assert(
         isPrepared ||
             status == PlaybackStatus.idle ||
             status == PlaybackStatus.loading ||
             status == PlaybackStatus.error,
       ),
       assert(
         (status == PlaybackStatus.error && errorCode != null) ||
             (status != PlaybackStatus.error && errorCode == null),
       );

  const PlaybackState.idle()
    : status = PlaybackStatus.idle,
      documentId = null,
      segmentIndex = 0,
      segmentCount = 0,
      segmentOffset = 0,
      generation = 0,
      isPrepared = false,
      voiceFallbackApplied = false,
      errorCode = null;

  final PlaybackStatus status;
  final String? documentId;
  final int segmentIndex;
  final int segmentCount;
  final int segmentOffset;
  final int generation;
  final bool isPrepared;
  final bool voiceFallbackApplied;
  final String? errorCode;
}
