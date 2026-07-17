import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/documents/data/document_database.dart';
import 'package:markdown_voice/features/documents/domain/document.dart';
import 'package:markdown_voice/features/documents/domain/document_failure.dart';
import 'package:markdown_voice/features/playback/domain/playback_progress.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('migrates version 1 data and enforces unique content hashes', () async {
    final directory = await Directory.systemTemp.createTemp(
      'markspeak-migration-',
    );
    addTearDown(() async {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final path = p.join(directory.path, 'migration.sqlite3');
    final versionOne = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (database) => database.execute('PRAGMA foreign_keys = ON'),
        onCreate: (database, _) async {
          await _createVersionOneSchema(database);
        },
      ),
    );
    await versionOne.insert('documents', {
      'id': 'legacy',
      'display_name': 'legacy.md',
      'local_path': 'documents/legacy.md',
      'content_hash': _contentHash,
      'size_bytes': 12,
      'imported_at': 1000,
      'last_opened_at': 2000,
    });
    await versionOne.close();

    final migrated = await DocumentDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    final legacy = await migrated.findDocumentById('legacy');
    expect(legacy?.encoding, 'utf-8');
    await expectLater(
      migrated.insertDocument(
        Document(
          id: 'duplicate',
          displayName: 'duplicate.md',
          localPath: 'documents/duplicate.md',
          contentHash: _contentHash,
          sizeBytes: 1,
          importedAt: DateTime.fromMillisecondsSinceEpoch(3000, isUtc: true),
          lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(3000, isUtc: true),
        ),
      ),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'database_write_failed',
        ),
      ),
    );
    await migrated.close();

    final inspection = await databaseFactoryFfi.openDatabase(path);
    final versionRows = await inspection.rawQuery('PRAGMA user_version');
    final version = versionRows.single.values.single as int;
    expect(version, DocumentDatabase.schemaVersion);
    final columns = await inspection.rawQuery('PRAGMA table_info(documents)');
    expect(columns.map((column) => column['name']), contains('encoding'));
    await inspection.close();
  });

  test(
    'progress upsert survives reopen and cascades on document delete',
    () async {
      final directory = await Directory.systemTemp.createTemp('markspeak-db-');
      addTearDown(() async {
        if (await directory.exists()) {
          await directory.delete(recursive: true);
        }
      });
      final path = p.join(directory.path, 'progress.sqlite3');
      var database = await DocumentDatabase.open(
        path: path,
        factory: databaseFactoryFfi,
      );
      final now = DateTime.utc(2026, 7, 16);
      await database.insertDocument(
        Document(
          id: 'document',
          displayName: 'document.md',
          localPath: 'documents/document.md',
          contentHash: _contentHash,
          sizeBytes: 10,
          importedAt: now,
          lastOpenedAt: now,
        ),
      );
      await database.saveProgress(
        PlaybackProgress(
          documentId: 'document',
          segmentIndex: 3,
          segmentOffset: 7,
          completed: false,
          updatedAt: now,
        ),
      );
      await database.close();

      database = await DocumentDatabase.open(
        path: path,
        factory: databaseFactoryFfi,
      );
      final restored = await database.loadProgress('document');
      expect(restored?.segmentIndex, 3);
      expect(restored?.segmentOffset, 7);
      expect(restored?.updatedAt, now);

      await database.deleteDocument('document');
      expect(await database.loadProgress('document'), isNull);
      await database.close();
    },
  );

  test('invalid persisted progress falls back to no resume position', () async {
    final directory = await Directory.systemTemp.createTemp(
      'markspeak-corrupt-progress-',
    );
    addTearDown(() async {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final invalidRows = <Map<String, Object>>[
      {
        'segment_index': -1,
        'segment_offset': 0,
        'completed': 0,
        'updated_at': 1000,
      },
      {
        'segment_index': 0,
        'segment_offset': -1,
        'completed': 0,
        'updated_at': 1000,
      },
      {
        'segment_index': 0,
        'segment_offset': 0,
        'completed': 2,
        'updated_at': 1000,
      },
      {
        'segment_index': 0,
        'segment_offset': 0,
        'completed': 0,
        'updated_at': 'invalid',
      },
      {
        'segment_index': 0,
        'segment_offset': 0,
        'completed': 0,
        'updated_at': 1 << 62,
      },
    ];

    for (var index = 0; index < invalidRows.length; index++) {
      final path = p.join(directory.path, 'progress-$index.sqlite3');
      var database = await DocumentDatabase.open(
        path: path,
        factory: databaseFactoryFfi,
      );
      final now = DateTime.utc(2026, 7, 16);
      await database.insertDocument(
        Document(
          id: 'document',
          displayName: 'document.md',
          localPath: 'documents/document.md',
          contentHash: index.toRadixString(16).padLeft(64, '0'),
          sizeBytes: 10,
          importedAt: now,
          lastOpenedAt: now,
        ),
      );
      await database.close();

      final rawDatabase = await databaseFactoryFfi.openDatabase(path);
      await rawDatabase.insert('playback_progress', {
        'document_id': 'document',
        ...invalidRows[index],
      });
      await rawDatabase.close();

      database = await DocumentDatabase.open(
        path: path,
        factory: databaseFactoryFfi,
      );
      expect(await database.loadProgress('document'), isNull);
      expect(await database.findDocumentById('document'), isNotNull);
      await database.saveProgress(
        PlaybackProgress(
          documentId: 'document',
          segmentIndex: 1,
          segmentOffset: 0,
          completed: false,
          updatedAt: now,
        ),
      );
      expect((await database.loadProgress('document'))?.segmentIndex, 1);
      await database.close();
    }
  });

  test(
    'failed close remains retryable and concurrent retries coalesce',
    () async {
      final controlledDatabase = _CloseControlledDatabase();
      final database = await DocumentDatabase.open(
        path: 'controlled.sqlite3',
        factory: _SingleDatabaseFactory(controlledDatabase),
      );

      await expectLater(
        database.close(),
        throwsA(
          isA<DocumentStorageFailure>().having(
            (failure) => failure.code,
            'code',
            'database_close_failed',
          ),
        ),
      );
      expect(controlledDatabase.closeCalls, 1);
      await expectLater(
        database.findDocumentById('closed'),
        throwsA(
          isA<DocumentStorageFailure>().having(
            (failure) => failure.code,
            'code',
            'database_closed',
          ),
        ),
      );

      controlledDatabase.failClose = false;
      controlledDatabase.closeGate = Completer<void>();
      final firstRetry = database.close();
      final concurrentRetry = database.close();
      await Future<void>.delayed(Duration.zero);

      expect(controlledDatabase.closeCalls, 2);
      controlledDatabase.closeGate!.complete();
      await Future.wait([firstRetry, concurrentRetry]);
      await database.close();
      expect(controlledDatabase.closeCalls, 2);
    },
  );

  test(
    'corrupt document metadata fails closed without deleting rows',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'markspeak-corrupt-documents-',
      );
      addTearDown(() async {
        if (await directory.exists()) {
          await directory.delete(recursive: true);
        }
      });
      final invalidUpdates = <Map<String, Object>>[
        {'id': ''},
        {'display_name': ''},
        {'display_name': '../outside.md'},
        {'local_path': '../outside.md'},
        {'local_path': 'documents/other.md'},
        {'content_hash': 'not-a-sha256'},
        {'size_bytes': -1},
        {'imported_at': 'invalid'},
        {'last_opened_at': 1 << 62},
        {'encoding': 'utf-16'},
      ];

      for (var index = 0; index < invalidUpdates.length; index++) {
        final path = p.join(directory.path, 'document-$index.sqlite3');
        var database = await DocumentDatabase.open(
          path: path,
          factory: databaseFactoryFfi,
        );
        final now = DateTime.utc(2026, 7, 16);
        await database.insertDocument(
          Document(
            id: 'document',
            displayName: 'document.md',
            localPath: 'documents/document.md',
            contentHash: _contentHash,
            sizeBytes: 10,
            importedAt: now,
            lastOpenedAt: now,
          ),
        );
        await database.close();

        final rawDatabase = await databaseFactoryFfi.openDatabase(path);
        await rawDatabase.update('documents', invalidUpdates[index]);
        await rawDatabase.close();

        database = await DocumentDatabase.open(
          path: path,
          factory: databaseFactoryFfi,
        );
        await expectLater(
          database.listDocuments(),
          throwsA(
            isA<DocumentStorageFailure>().having(
              (failure) => failure.code,
              'code',
              'database_corrupt_document',
            ),
          ),
          reason: 'invalid update ${invalidUpdates[index]}',
        );
        await database.close();

        final inspection = await databaseFactoryFfi.openDatabase(path);
        expect(await inspection.query('documents'), hasLength(1));
        await inspection.close();
      }
    },
  );

  test('invalid document writes are rejected before mutation', () async {
    final directory = await Directory.systemTemp.createTemp(
      'markspeak-invalid-document-write-',
    );
    addTearDown(() async {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final database = await DocumentDatabase.open(
      path: p.join(directory.path, 'documents.sqlite3'),
      factory: databaseFactoryFfi,
    );
    addTearDown(database.close);
    final now = DateTime.utc(2026, 7, 16);
    final invalidDocuments = [
      Document(
        id: '../document',
        displayName: 'document.md',
        localPath: 'documents/document.md',
        contentHash: _contentHash,
        sizeBytes: 10,
        importedAt: now,
        lastOpenedAt: now,
      ),
      Document(
        id: 'document',
        displayName: '../document.md',
        localPath: 'documents/document.md',
        contentHash: _contentHash,
        sizeBytes: 10,
        importedAt: now,
        lastOpenedAt: now,
      ),
      Document(
        id: 'document',
        displayName: 'document.md',
        localPath: 'documents/other.md',
        contentHash: _contentHash,
        sizeBytes: 10,
        importedAt: now,
        lastOpenedAt: now,
      ),
      Document(
        id: 'document',
        displayName: 'document.md',
        localPath: 'documents/document.md',
        contentHash: 'not-a-sha256',
        sizeBytes: 10,
        importedAt: now,
        lastOpenedAt: now,
      ),
      Document(
        id: 'document',
        displayName: 'document.md',
        localPath: 'documents/document.md',
        contentHash: _contentHash,
        sizeBytes: 10,
        importedAt: now,
        lastOpenedAt: now,
        encoding: 'utf-16',
      ),
    ];

    for (final document in invalidDocuments) {
      await expectLater(
        database.insertDocument(document),
        throwsA(
          isA<DocumentStorageFailure>().having(
            (failure) => failure.code,
            'code',
            'database_invalid_document',
          ),
        ),
      );
    }

    expect(await database.listDocuments(), isEmpty);
  });

  test('invalid progress writes are rejected before mutation', () async {
    final directory = await Directory.systemTemp.createTemp(
      'markspeak-invalid-progress-write-',
    );
    addTearDown(() async {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final database = await DocumentDatabase.open(
      path: p.join(directory.path, 'progress.sqlite3'),
      factory: databaseFactoryFfi,
    );
    addTearDown(database.close);

    await expectLater(
      database.saveProgress(
        PlaybackProgress(
          documentId: '../document',
          segmentIndex: 0,
          segmentOffset: 0,
          completed: false,
          updatedAt: DateTime.utc(2026, 7, 16),
        ),
      ),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'database_invalid_progress',
        ),
      ),
    );

    expect(await database.loadProgress('../document'), isNull);
  });
}

const _contentHash =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

final class _SingleDatabaseFactory implements DatabaseFactory {
  _SingleDatabaseFactory(this.database);

  final Database database;

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    return database;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _CloseControlledDatabase implements Database {
  bool failClose = true;
  int closeCalls = 0;
  Completer<void>? closeGate;
  bool _isOpen = true;

  @override
  bool get isOpen => _isOpen;

  @override
  String get path => 'controlled.sqlite3';

  @override
  Future<void> close() async {
    closeCalls++;
    if (failClose) {
      throw StateError('simulated close failure');
    }
    final gate = closeGate;
    if (gate != null) {
      await gate.future;
    }
    _isOpen = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _createVersionOneSchema(Database database) async {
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
