import '../../playback/domain/playback_progress.dart';
import '../domain/document.dart';

final class DocumentListItem {
  const DocumentListItem({required this.document, required this.progress});

  final Document document;
  final PlaybackProgress? progress;
}
