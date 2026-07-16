import '../../playback/domain/playback_progress.dart';

final class Document {
  const Document({
    required this.id,
    required this.displayName,
    required this.localPath,
    required this.contentHash,
    required this.sizeBytes,
    required this.importedAt,
    required this.lastOpenedAt,
    this.encoding = 'utf-8',
  }) : assert(id != ''),
       assert(displayName != ''),
       assert(localPath != ''),
       assert(contentHash != ''),
       assert(sizeBytes >= 0),
       assert(encoding != '');

  final String id;
  final String displayName;
  final String localPath;
  final String contentHash;
  final int sizeBytes;
  final DateTime importedAt;
  final DateTime lastOpenedAt;
  final String encoding;

  Document withLastOpenedAt(DateTime value) {
    return Document(
      id: id,
      displayName: displayName,
      localPath: localPath,
      contentHash: contentHash,
      sizeBytes: sizeBytes,
      importedAt: importedAt,
      lastOpenedAt: value,
      encoding: encoding,
    );
  }
}

final class ImportedDocument {
  const ImportedDocument({
    required this.document,
    required this.alreadyImported,
  });

  final Document document;
  final bool alreadyImported;
}

final class OpenedDocument {
  const OpenedDocument({
    required this.document,
    required this.markdown,
    required this.progress,
  });

  final Document document;
  final String markdown;
  final PlaybackProgress? progress;
}
