import 'dart:convert';
import 'dart:typed_data';

import 'package:markdown_voice/features/documents/domain/document.dart';
import 'package:markdown_voice/features/documents/domain/document_failure.dart';
import 'package:markdown_voice/features/documents/domain/document_import_source.dart';
import 'package:markdown_voice/features/documents/domain/document_repository.dart';
import 'package:markdown_voice/features/playback/domain/playback_progress.dart';

final class FakeDocumentRepository implements DocumentRepository {
  FakeDocumentRepository({List<OpenedDocument> documents = const []}) {
    for (final opened in documents) {
      _documents[opened.document.id] = opened.document;
      _markdown[opened.document.id] = opened.markdown;
      if (opened.progress case final progress?) {
        _progress[opened.document.id] = progress;
      }
    }
  }

  final _documents = <String, Document>{};
  final _markdown = <String, String>{};
  final _progress = <String, PlaybackProgress>{};
  final savedProgress = <PlaybackProgress>[];

  Object? listError;
  Object? openError;
  Object? importError;
  Object? deleteError;
  Future<void>? listGate;
  Future<void>? openGate;
  bool isClosed = false;
  int listCalls = 0;
  int openCalls = 0;
  int _sequence = 0;

  @override
  Future<void> close() async => isClosed = true;

  @override
  Future<void> deleteDocument(String documentId) async {
    if (deleteError case final error?) {
      throw error;
    }
    if (!_documents.containsKey(documentId)) {
      throw const DocumentNotFoundFailure();
    }
    _documents.remove(documentId);
    _markdown.remove(documentId);
    _progress.remove(documentId);
  }

  @override
  Future<ImportedDocument> importSource(DocumentImportSource source) async {
    if (importError case final error?) {
      throw error;
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in source.openRead()) {
      bytes.add(chunk);
    }
    final markdown = utf8.decode(bytes.takeBytes());
    for (final entry in _markdown.entries) {
      if (entry.value == markdown) {
        return ImportedDocument(
          document: _documents[entry.key]!,
          alreadyImported: true,
        );
      }
    }

    final id = 'document-${++_sequence}';
    final now = DateTime.utc(2026, 7, 16, 10, _sequence);
    final document = Document(
      id: id,
      displayName: source.displayName,
      localPath: 'documents/$id.md',
      contentHash: 'fake-hash-$id',
      sizeBytes: utf8.encode(markdown).length,
      importedAt: now,
      lastOpenedAt: now,
    );
    _documents[id] = document;
    _markdown[id] = markdown;
    return ImportedDocument(document: document, alreadyImported: false);
  }

  @override
  Future<List<Document>> listDocuments() async {
    listCalls++;
    if (listError case final error?) {
      throw error;
    }
    final documents = _documents.values.toList();
    documents.sort(
      (left, right) => right.lastOpenedAt.compareTo(left.lastOpenedAt),
    );
    final gate = listGate;
    if (gate != null) {
      await gate;
    }
    return documents;
  }

  @override
  Future<PlaybackProgress?> loadProgress(String documentId) async {
    return _progress[documentId];
  }

  @override
  Future<OpenedDocument> openDocument(String documentId) async {
    openCalls++;
    final gate = openGate;
    if (gate != null) {
      await gate;
    }
    if (openError case final error?) {
      throw error;
    }
    final document = _documents[documentId];
    final markdown = _markdown[documentId];
    if (document == null || markdown == null) {
      throw const DocumentNotFoundFailure();
    }
    return OpenedDocument(
      document: document,
      markdown: markdown,
      progress: _progress[documentId],
    );
  }

  @override
  Future<void> save(PlaybackProgress progress) async {
    savedProgress.add(progress);
    _progress[progress.documentId] = progress;
  }
}

final class MemoryDocumentImportSource implements DocumentImportSource {
  MemoryDocumentImportSource({
    required this.displayName,
    required String markdown,
  }) : _bytes = Uint8List.fromList(utf8.encode(markdown));

  final Uint8List _bytes;

  @override
  final String displayName;

  @override
  int get declaredSizeBytes => _bytes.length;

  @override
  Stream<List<int>> openRead() => Stream.value(_bytes);
}

OpenedDocument fakeOpenedDocument({
  String id = 'document-a',
  String displayName = 'sample.md',
  String markdown = '# 제목\n\n첫 문단입니다.\n\n두 번째 문단입니다.',
  PlaybackProgress? progress,
}) {
  final importedAt = DateTime.utc(2026, 7, 16, 9);
  return OpenedDocument(
    document: Document(
      id: id,
      displayName: displayName,
      localPath: 'documents/$id.md',
      contentHash: 'hash-$id',
      sizeBytes: utf8.encode(markdown).length,
      importedAt: importedAt,
      lastOpenedAt: importedAt,
    ),
    markdown: markdown,
    progress: progress,
  );
}
