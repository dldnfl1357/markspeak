import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../playback/domain/playback_progress.dart';
import '../domain/document.dart';
import '../domain/document_failure.dart';
import 'document_metadata_store.dart';
import 'document_storage_layout.dart';

final class DocumentDatabase implements DocumentMetadataStore {
  DocumentDatabase._(this._database);

  static const int schemaVersion = 2;

  final Database _database;
  bool _closed = false;
  bool _closeCompleted = false;
  Future<void>? _closeInFlight;

  static Future<DocumentDatabase> open({
    required String path,
    DatabaseFactory? factory,
  }) async {
    try {
      final database = await (factory ?? databaseFactory).openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: schemaVersion,
          onConfigure: _onConfigure,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
        ),
      );
      return DocumentDatabase._(database);
    } catch (_) {
      throw const DocumentStorageFailure('database_open_failed');
    }
  }

  static Future<DocumentDatabase> inApplicationSupportDirectory() async {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    return open(path: p.join(directory.path, 'markspeak.sqlite3'));
  }

  @override
  Future<void> close() async {
    if (_closeCompleted) {
      return;
    }
    final activeClose = _closeInFlight;
    if (activeClose != null) {
      await activeClose;
      return;
    }
    _closed = true;
    final operation = _closeDatabase();
    _closeInFlight = operation;
    try {
      await operation;
    } finally {
      _closeInFlight = null;
    }
  }

  Future<void> _closeDatabase() async {
    try {
      await _database.close();
      _closeCompleted = true;
    } catch (_) {
      throw const DocumentStorageFailure('database_close_failed');
    }
  }

  @override
  Future<void> deleteDocument(String documentId) {
    return _write('database_delete_failed', () async {
      await _database.transaction((transaction) async {
        await transaction.delete(
          'documents',
          where: 'id = ?',
          whereArgs: [documentId],
        );
      });
    });
  }

  @override
  Future<Document?> findDocumentByContentHash(String contentHash) {
    return _read('database_read_failed', () async {
      final rows = await _database.query(
        'documents',
        where: 'content_hash = ?',
        whereArgs: [contentHash],
        limit: 1,
      );
      return rows.isEmpty ? null : _documentFromRow(rows.single);
    });
  }

  @override
  Future<Document?> findDocumentById(String documentId) {
    return _read('database_read_failed', () async {
      final rows = await _database.query(
        'documents',
        where: 'id = ?',
        whereArgs: [documentId],
        limit: 1,
      );
      return rows.isEmpty ? null : _documentFromRow(rows.single);
    });
  }

  @override
  Future<void> insertDocument(Document document) {
    return _write('database_write_failed', () async {
      await _database.transaction((transaction) async {
        await transaction.insert('documents', _documentToRow(document));
      });
    });
  }

  @override
  Future<List<Document>> listDocuments() {
    return _read('database_read_failed', () async {
      final rows = await _database.query(
        'documents',
        orderBy: 'last_opened_at DESC, imported_at DESC, id ASC',
      );
      return List.unmodifiable(rows.map(_documentFromRow));
    });
  }

  @override
  Future<PlaybackProgress?> loadProgress(String documentId) {
    return _read('database_read_failed', () async {
      final rows = await _database.query(
        'playback_progress',
        where: 'document_id = ?',
        whereArgs: [documentId],
        limit: 1,
      );
      if (rows.isEmpty) {
        return null;
      }
      return _progressFromRow(rows.single, expectedDocumentId: documentId);
    });
  }

  @override
  Future<void> saveProgress(PlaybackProgress progress) {
    return _write('database_write_failed', () async {
      if (!DocumentStorageLayout.isValidDocumentId(progress.documentId) ||
          progress.segmentIndex < 0 ||
          progress.segmentOffset < 0) {
        throw const DocumentStorageFailure('database_invalid_progress');
      }
      await _database.insert('playback_progress', {
        'document_id': progress.documentId,
        'segment_index': progress.segmentIndex,
        'segment_offset': progress.segmentOffset,
        'completed': progress.completed ? 1 : 0,
        'updated_at': progress.updatedAt.toUtc().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  @override
  Future<void> updateLastOpenedAt(String documentId, DateTime value) {
    return _write('database_write_failed', () async {
      final changed = await _database.update(
        'documents',
        {'last_opened_at': value.toUtc().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [documentId],
      );
      if (changed != 1) {
        throw const DocumentNotFoundFailure();
      }
    });
  }

  static Future<void> _onConfigure(Database database) async {
    await database.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _onCreate(Database database, int version) async {
    await _createVersionOneSchema(database);
    if (version >= 2) {
      await _migrateVersionOneToTwo(database);
    }
  }

  static Future<void> _onUpgrade(
    Database database,
    int oldVersion,
    int newVersion,
  ) async {
    var version = oldVersion;
    while (version < newVersion) {
      if (version == 1) {
        await _migrateVersionOneToTwo(database);
      } else {
        throw StateError('Unsupported database schema version: $version');
      }
      version++;
    }
  }

  static Future<void> _createVersionOneSchema(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE documents (
        id TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        local_path TEXT NOT NULL UNIQUE,
        content_hash TEXT NOT NULL,
        size_bytes INTEGER NOT NULL,
        imported_at INTEGER NOT NULL,
        last_opened_at INTEGER NOT NULL
      )
    ''');
    await database.execute('''
      CREATE TABLE playback_progress (
        document_id TEXT PRIMARY KEY
          REFERENCES documents(id) ON DELETE CASCADE,
        segment_index INTEGER NOT NULL DEFAULT 0,
        segment_offset INTEGER NOT NULL DEFAULT 0,
        completed INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  static Future<void> _migrateVersionOneToTwo(DatabaseExecutor database) async {
    await database.execute(
      "ALTER TABLE documents ADD COLUMN encoding TEXT NOT NULL DEFAULT 'utf-8'",
    );
    await database.execute('''
      CREATE UNIQUE INDEX documents_content_hash_unique
      ON documents(content_hash)
    ''');
  }

  static Document _documentFromRow(Map<String, Object?> row) {
    final id = row['id'];
    final displayName = row['display_name'];
    final localPath = row['local_path'];
    final contentHash = row['content_hash'];
    final sizeBytes = row['size_bytes'];
    final importedAtMilliseconds = row['imported_at'];
    final lastOpenedAtMilliseconds = row['last_opened_at'];
    final encoding = row['encoding'];
    if (id is! String ||
        !DocumentStorageLayout.isValidDocumentId(id) ||
        displayName is! String ||
        !_isValidDisplayName(displayName) ||
        localPath is! String ||
        DocumentStorageLayout.documentIdFromRelativePath(localPath) != id ||
        contentHash is! String ||
        !_contentHashPattern.hasMatch(contentHash) ||
        sizeBytes is! int ||
        sizeBytes < 0 ||
        importedAtMilliseconds is! int ||
        lastOpenedAtMilliseconds is! int ||
        encoding is! String ||
        encoding != 'utf-8') {
      throw const DocumentStorageFailure('database_corrupt_document');
    }

    DateTime importedAt;
    DateTime lastOpenedAt;
    try {
      importedAt = DateTime.fromMillisecondsSinceEpoch(
        importedAtMilliseconds,
        isUtc: true,
      );
      lastOpenedAt = DateTime.fromMillisecondsSinceEpoch(
        lastOpenedAtMilliseconds,
        isUtc: true,
      );
    } on ArgumentError {
      throw const DocumentStorageFailure('database_corrupt_document');
    }
    return Document(
      id: id,
      displayName: displayName,
      localPath: localPath,
      contentHash: contentHash,
      sizeBytes: sizeBytes,
      importedAt: importedAt,
      lastOpenedAt: lastOpenedAt,
      encoding: encoding,
    );
  }

  static final RegExp _contentHashPattern = RegExp(r'^[a-f0-9]{64}$');
  static final RegExp _displayNameControlPattern = RegExp(r'[\x00-\x1F\x7F]');

  static bool _isValidDisplayName(String value) {
    if (value.isEmpty || value.trim() != value) {
      return false;
    }
    final portable = value.replaceAll('\\', '/');
    final extension = p.posix.extension(value).toLowerCase();
    return portable == p.posix.basename(portable) &&
        !_displayNameControlPattern.hasMatch(value) &&
        (extension == '.md' || extension == '.markdown');
  }

  static Map<String, Object?> _documentToRow(Document document) {
    if (!DocumentStorageLayout.isValidDocumentId(document.id) ||
        !_isValidDisplayName(document.displayName) ||
        DocumentStorageLayout.documentIdFromRelativePath(document.localPath) !=
            document.id ||
        !_contentHashPattern.hasMatch(document.contentHash) ||
        document.sizeBytes < 0 ||
        document.encoding != 'utf-8') {
      throw const DocumentStorageFailure('database_invalid_document');
    }
    return {
      'id': document.id,
      'display_name': document.displayName,
      'local_path': document.localPath,
      'content_hash': document.contentHash,
      'size_bytes': document.sizeBytes,
      'imported_at': document.importedAt.toUtc().millisecondsSinceEpoch,
      'last_opened_at': document.lastOpenedAt.toUtc().millisecondsSinceEpoch,
      'encoding': document.encoding,
    };
  }

  static PlaybackProgress? _progressFromRow(
    Map<String, Object?> row, {
    required String expectedDocumentId,
  }) {
    final documentId = row['document_id'];
    final segmentIndex = row['segment_index'];
    final segmentOffset = row['segment_offset'];
    final completed = row['completed'];
    final updatedAtMilliseconds = row['updated_at'];
    if (documentId is! String ||
        documentId.isEmpty ||
        documentId != expectedDocumentId ||
        segmentIndex is! int ||
        segmentIndex < 0 ||
        segmentOffset is! int ||
        segmentOffset < 0 ||
        completed is! int ||
        (completed != 0 && completed != 1) ||
        updatedAtMilliseconds is! int) {
      return null;
    }

    DateTime updatedAt;
    try {
      updatedAt = DateTime.fromMillisecondsSinceEpoch(
        updatedAtMilliseconds,
        isUtc: true,
      );
    } on ArgumentError {
      return null;
    }
    return PlaybackProgress(
      documentId: documentId,
      segmentIndex: segmentIndex,
      segmentOffset: segmentOffset,
      completed: completed == 1,
      updatedAt: updatedAt,
    );
  }

  Future<T> _read<T>(String code, Future<T> Function() operation) async {
    _ensureOpen();
    try {
      return await operation();
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw DocumentStorageFailure(code);
    }
  }

  Future<void> _write(String code, Future<void> Function() operation) async {
    _ensureOpen();
    try {
      await operation();
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw DocumentStorageFailure(code);
    }
  }

  void _ensureOpen() {
    if (_closed) {
      throw const DocumentStorageFailure('database_closed');
    }
  }
}
