import '../../playback/domain/playback_progress.dart';
import '../domain/document.dart';

abstract interface class DocumentMetadataStore {
  Future<Document?> findDocumentById(String documentId);

  Future<Document?> findDocumentByContentHash(String contentHash);

  Future<List<Document>> listDocuments();

  Future<void> insertDocument(Document document);

  Future<void> updateLastOpenedAt(String documentId, DateTime value);

  Future<void> deleteDocument(String documentId);

  Future<PlaybackProgress?> loadProgress(String documentId);

  Future<void> saveProgress(PlaybackProgress progress);

  Future<void> close();
}
