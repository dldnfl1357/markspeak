import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../playback/domain/playback_progress.dart';
import '../domain/document.dart';
import '../domain/document_failure.dart';
import '../domain/document_import_source.dart';
import '../domain/document_repository.dart';
import 'document_database.dart';
import 'document_file_store.dart';
import 'document_metadata_store.dart';
import 'document_storage_layout.dart';

final class LocalDocumentRepository implements DocumentRepository {
  static const _initializationCleanupAttempts = 2;

  factory LocalDocumentRepository({
    required DocumentMetadataStore metadataStore,
    required DocumentFileStore fileStore,
    String Function()? idGenerator,
    DateTime Function()? clock,
    int maximumFileBytes = 5 * 1024 * 1024,
  }) {
    return LocalDocumentRepository._(
      metadataStore,
      fileStore,
      idGenerator ?? const Uuid().v4,
      clock ?? DateTime.now,
      maximumFileBytes,
    );
  }

  LocalDocumentRepository._(
    this._metadataStore,
    this._fileStore,
    this._idGenerator,
    this._clock,
    this.maximumFileBytes,
  ) : assert(maximumFileBytes > 0);

  final DocumentMetadataStore _metadataStore;
  final DocumentFileStore _fileStore;
  final String Function() _idGenerator;
  final DateTime Function() _clock;
  final _executor = _SerialExecutor();

  final int maximumFileBytes;
  bool _closed = false;
  bool _metadataClosed = false;

  static Future<LocalDocumentRepository> open({
    required DocumentMetadataStore metadataStore,
    required DocumentFileStore fileStore,
  }) async {
    final repository = LocalDocumentRepository(
      metadataStore: metadataStore,
      fileStore: fileStore,
    );
    try {
      await repository.recoverInterruptedDeletions();
      await repository.recoverInterruptedImports();
      return repository;
    } catch (error, stackTrace) {
      await repository._closeAfterInitializationFailure();
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  static Future<LocalDocumentRepository> inApplicationSupportDirectory() async {
    final root = await getApplicationSupportDirectory();
    await root.create(recursive: true);
    final database = await DocumentDatabase.open(
      path: p.join(root.path, 'markspeak.sqlite3'),
    );
    return open(
      metadataStore: database,
      fileStore: IoDocumentFileStore(rootDirectory: root),
    );
  }

  @override
  Future<void> close() => _executor.run(() async {
    if (_metadataClosed) {
      return;
    }
    _closed = true;
    await _metadataStore.close();
    _metadataClosed = true;
  });

  @override
  Future<void> deleteDocument(String documentId) => _executor.run(() async {
    _ensureOpen();
    final document = await _metadataStore.findDocumentById(documentId);
    if (document == null) {
      throw const DocumentNotFoundFailure();
    }

    final deletion = await _fileStore.stageDelete(document.localPath);
    try {
      await _metadataStore.deleteDocument(documentId);
    } catch (error, stackTrace) {
      try {
        await _fileStore.rollbackDelete(deletion);
      } catch (_) {
        throw const DocumentStorageFailure('delete_rollback_failed');
      }
      _throwStable(error, stackTrace, fallbackCode: 'metadata_delete_failed');
    }
    await _commitDeleteOrDefer(deletion);
  });

  @override
  Future<ImportedDocument> importSource(DocumentImportSource source) {
    return _executor.run(() async {
      _ensureOpen();
      final displayName = _normalizeDisplayName(source.displayName);
      final declaredSize = source.declaredSizeBytes;
      if (declaredSize != null && declaredSize > maximumFileBytes) {
        throw DocumentTooLargeFailure(
          maximumBytes: maximumFileBytes,
          actualBytes: declaredSize,
        );
      }
      if (declaredSize != null && declaredSize < 0) {
        throw const DocumentStorageFailure('source_size_invalid');
      }

      final bytes = await _readAndValidate(source);
      final contentHash = sha256.convert(bytes).toString();
      final existing = await _metadataStore.findDocumentByContentHash(
        contentHash,
      );
      if (existing != null) {
        try {
          await _readStoredCopy(existing);
        } on CorruptDocumentCopyFailure {
          if (await _fileStore.exists(existing.localPath)) {
            await _fileStore.replaceAtomically(existing.localPath, bytes);
          } else {
            await _fileStore.writeAtomically(existing.localPath, bytes);
          }
        }
        final openedAt = _now();
        await _metadataStore.updateLastOpenedAt(existing.id, openedAt);
        return ImportedDocument(
          document: existing.withLastOpenedAt(openedAt),
          alreadyImported: true,
        );
      }

      final id = _idGenerator();
      if (!DocumentStorageLayout.isValidDocumentId(id)) {
        throw const DocumentStorageFailure('document_id_invalid');
      }
      final localPath = DocumentStorageLayout.relativeDocumentPath(id);
      final importedAt = _now();
      final document = Document(
        id: id,
        displayName: displayName,
        localPath: localPath,
        contentHash: contentHash,
        sizeBytes: bytes.length,
        importedAt: importedAt,
        lastOpenedAt: importedAt,
      );

      await _fileStore.writeAtomically(localPath, bytes);
      try {
        await _metadataStore.insertDocument(document);
      } catch (error, stackTrace) {
        try {
          await _removeImportedFile(localPath);
        } catch (_) {
          throw const DocumentStorageFailure('import_rollback_failed');
        }
        _throwStable(error, stackTrace, fallbackCode: 'metadata_write_failed');
      }
      return ImportedDocument(document: document, alreadyImported: false);
    });
  }

  @override
  Future<List<Document>> listDocuments() => _executor.run(() async {
    _ensureOpen();
    return _metadataStore.listDocuments();
  });

  @override
  Future<PlaybackProgress?> loadProgress(String documentId) {
    return _executor.run(() async {
      _ensureOpen();
      return _metadataStore.loadProgress(documentId);
    });
  }

  Future<void> recoverInterruptedDeletions() => _executor.run(() async {
    _ensureOpen();
    final deletions = await _fileStore.listStagedDeletions();
    for (final deletion in deletions) {
      final documentId = DocumentStorageLayout.documentIdFromRelativePath(
        deletion.originalRelativePath,
      );
      final document = documentId == null
          ? null
          : await _metadataStore.findDocumentById(documentId);
      if (document?.localPath == deletion.originalRelativePath) {
        await _fileStore.rollbackDelete(deletion);
      } else {
        await _fileStore.commitDelete(deletion);
      }
    }
  });

  Future<void> recoverInterruptedImports() => _executor.run(() async {
    _ensureOpen();
    final artifacts = await _fileStore.listDocumentImportArtifacts();
    final documents = await _metadataStore.listDocuments();
    final retainedPaths = documents
        .map((document) => document.localPath)
        .toSet();
    for (final artifact in artifacts) {
      final isTemporary = artifact.endsWith('.part');
      if (!isTemporary && retainedPaths.contains(artifact)) {
        continue;
      }
      final deletion = await _fileStore.stageDelete(artifact);
      await _commitDeleteOrDefer(deletion);
    }
  });

  @override
  Future<OpenedDocument> openDocument(String documentId) {
    return _executor.run(() async {
      _ensureOpen();
      final document = await _metadataStore.findDocumentById(documentId);
      if (document == null) {
        throw const DocumentNotFoundFailure();
      }
      final markdown = await _readStoredCopy(document);
      final openedAt = _now();
      await _metadataStore.updateLastOpenedAt(document.id, openedAt);
      final progress = await _metadataStore.loadProgress(document.id);
      return OpenedDocument(
        document: document.withLastOpenedAt(openedAt),
        markdown: markdown,
        progress: progress,
      );
    });
  }

  @override
  Future<void> save(PlaybackProgress progress) => _executor.run(() async {
    _ensureOpen();
    await _metadataStore.saveProgress(progress);
  });

  Future<Uint8List> _readAndValidate(DocumentImportSource source) async {
    final builder = BytesBuilder(copy: false);
    var totalBytes = 0;
    try {
      await for (final chunk in source.openRead()) {
        totalBytes += chunk.length;
        if (totalBytes > maximumFileBytes) {
          throw DocumentTooLargeFailure(
            maximumBytes: maximumFileBytes,
            actualBytes: totalBytes,
          );
        }
        builder.add(chunk);
      }
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentStorageFailure('source_read_failed');
    }

    final bytes = builder.takeBytes();
    if (bytes.contains(0)) {
      throw const InvalidDocumentContentFailure();
    }
    _decodeUtf8(bytes);
    return bytes;
  }

  Future<String> _readStoredCopy(Document document) async {
    final actualSizeBytes = await _fileStore.lengthIfExists(document.localPath);
    if (actualSizeBytes == null ||
        actualSizeBytes != document.sizeBytes ||
        actualSizeBytes > maximumFileBytes) {
      throw const CorruptDocumentCopyFailure();
    }
    late final List<int> bytes;
    try {
      bytes = await _fileStore.readBounded(
        document.localPath,
        maximumBytes: document.sizeBytes,
      );
    } on DocumentStorageFailure catch (failure) {
      if (failure.operationCode == DocumentFileStore.readLimitExceededCode) {
        throw const CorruptDocumentCopyFailure();
      }
      rethrow;
    }
    return _decodeStoredCopy(document, bytes);
  }

  Future<void> _removeImportedFile(String localPath) async {
    final deletion = await _fileStore.stageDelete(localPath);
    await _fileStore.commitDelete(deletion);
  }

  Future<void> _commitDeleteOrDefer(StagedDocumentDeletion deletion) async {
    try {
      await _fileStore.commitDelete(deletion);
    } on DocumentStorageFailure {
      // Staging remains a durable cleanup record for startup recovery.
    }
  }

  Future<void> _closeAfterInitializationFailure() async {
    for (var attempt = 0; attempt < _initializationCleanupAttempts; attempt++) {
      try {
        await close();
        return;
      } catch (_) {
        // Preserve the startup recovery failure while retrying transient cleanup.
      }
    }
  }

  DateTime _now() => _clock().toUtc();

  void _ensureOpen() {
    if (_closed) {
      throw const DocumentStorageFailure('repository_closed');
    }
  }

  static String _decodeUtf8(List<int> bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      throw const InvalidDocumentEncodingFailure();
    }
  }

  static String _decodeStoredCopy(Document document, List<int> bytes) {
    if (bytes.length != document.sizeBytes ||
        bytes.contains(0) ||
        sha256.convert(bytes).toString() != document.contentHash) {
      throw const CorruptDocumentCopyFailure();
    }
    try {
      return _decodeUtf8(bytes);
    } on InvalidDocumentEncodingFailure {
      throw const CorruptDocumentCopyFailure();
    }
  }

  static String _normalizeDisplayName(String value) {
    final portable = value.replaceAll('\\', '/');
    final basename = p.posix
        .basename(portable)
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '_')
        .trim();
    final extension = p.posix.extension(basename).toLowerCase();
    if (basename.isEmpty || (extension != '.md' && extension != '.markdown')) {
      throw const UnsupportedDocumentFailure();
    }
    return basename;
  }

  static Never _throwStable(
    Object error,
    StackTrace stackTrace, {
    required String fallbackCode,
  }) {
    if (error is DocumentFailure) {
      Error.throwWithStackTrace(error, stackTrace);
    }
    Error.throwWithStackTrace(DocumentStorageFailure(fallbackCode), stackTrace);
  }
}

final class _SerialExecutor {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(FutureOr<T> Function() action) {
    final operation = _tail.then((_) => action());
    _tail = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }
}
