import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/documents/application/import_document.dart';
import 'package:markdown_voice/features/documents/domain/document.dart';
import 'package:markdown_voice/features/documents/domain/document_import_source.dart';
import 'package:markdown_voice/features/documents/domain/document_repository.dart';
import 'package:markdown_voice/features/playback/domain/playback_progress.dart';

void main() {
  test(
    'returns null without calling the repository when picking is cancelled',
    () async {
      final repository = _RecordingDocumentRepository();
      final importDocument = ImportDocument(
        picker: const _FakeDocumentPicker(null),
        repository: repository,
      );

      expect(await importDocument(), isNull);
      expect(repository.importCalls, 0);
    },
  );

  test('passes the selected source to the repository', () async {
    const source = _MemoryDocumentSource();
    final repository = _RecordingDocumentRepository();
    final importDocument = ImportDocument(
      picker: const _FakeDocumentPicker(source),
      repository: repository,
    );

    final result = await importDocument();

    expect(result?.document.id, 'document-id');
    expect(result?.alreadyImported, isFalse);
    expect(repository.importCalls, 1);
    expect(repository.lastSource, same(source));
  });
}

final class _FakeDocumentPicker implements DocumentPicker {
  const _FakeDocumentPicker(this.source);

  final DocumentImportSource? source;

  @override
  Future<DocumentImportSource?> pickMarkdownDocument() async => source;
}

final class _MemoryDocumentSource implements DocumentImportSource {
  const _MemoryDocumentSource();

  @override
  int get declaredSizeBytes => 3;

  @override
  String get displayName => 'document.md';

  @override
  Stream<List<int>> openRead() => Stream.value(const [1, 2, 3]);
}

final class _RecordingDocumentRepository implements DocumentRepository {
  int importCalls = 0;
  DocumentImportSource? lastSource;

  @override
  Future<ImportedDocument> importSource(DocumentImportSource source) async {
    importCalls++;
    lastSource = source;
    final now = DateTime.utc(2026, 7, 16);
    return ImportedDocument(
      document: Document(
        id: 'document-id',
        displayName: source.displayName,
        localPath: 'documents/document-id.md',
        contentHash: 'content-hash',
        sizeBytes: source.declaredSizeBytes ?? 0,
        importedAt: now,
        lastOpenedAt: now,
      ),
      alreadyImported: false,
    );
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> deleteDocument(String documentId) =>
      throw UnsupportedError('not used');

  @override
  Future<List<Document>> listDocuments() => throw UnsupportedError('not used');

  @override
  Future<PlaybackProgress?> loadProgress(String documentId) =>
      throw UnsupportedError('not used');

  @override
  Future<OpenedDocument> openDocument(String documentId) =>
      throw UnsupportedError('not used');

  @override
  Future<void> save(PlaybackProgress progress) =>
      throw UnsupportedError('not used');
}
