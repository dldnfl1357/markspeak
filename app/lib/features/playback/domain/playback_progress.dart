abstract interface class PlaybackProgressStore {
  Future<void> save(PlaybackProgress progress);
}

final class PlaybackProgress {
  const PlaybackProgress({
    required this.documentId,
    required this.segmentIndex,
    required this.segmentOffset,
    required this.completed,
    required this.updatedAt,
  }) : assert(documentId != ''),
       assert(segmentIndex >= 0),
       assert(segmentOffset >= 0);

  /// For an unfinished document, this is the next segment to speak. For a
  /// completed document, it is the final completed segment.
  final int segmentIndex;
  final String documentId;
  final int segmentOffset;
  final bool completed;
  final DateTime updatedAt;
}
