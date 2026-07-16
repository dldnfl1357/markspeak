import '../../playback/domain/playback_progress.dart';
import 'document.dart';
import 'document_import_source.dart';

abstract interface class DocumentRepository implements PlaybackProgressStore {
  Future<ImportedDocument> importSource(DocumentImportSource source);

  Future<List<Document>> listDocuments();

  Future<OpenedDocument> openDocument(String documentId);

  Future<void> deleteDocument(String documentId);

  Future<PlaybackProgress?> loadProgress(String documentId);

  Future<void> close();
}
