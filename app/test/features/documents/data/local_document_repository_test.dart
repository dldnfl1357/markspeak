import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/documents/data/document_database.dart';
import 'package:markdown_voice/features/documents/data/document_file_store.dart';
import 'package:markdown_voice/features/documents/data/document_metadata_store.dart';
import 'package:markdown_voice/features/documents/data/file_document_import_source.dart';
import 'package:markdown_voice/features/documents/data/local_document_repository.dart';
import 'package:markdown_voice/features/documents/domain/document.dart';
import 'package:markdown_voice/features/documents/domain/document_failure.dart';
import 'package:markdown_voice/features/documents/domain/document_import_source.dart';
import 'package:markdown_voice/features/playback/domain/playback_progress.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory root;
  late DocumentDatabase database;
  late _ControllableDocumentMetadataStore metadataStore;
  late _ControllableDocumentFileStore fileStore;
  late LocalDocumentRepository repository;
  late List<String> ids;
  late DateTime now;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('markspeak-repository-');
    database = await DocumentDatabase.open(
      path: p.join(root.path, 'test.sqlite3'),
      factory: databaseFactoryFfi,
    );
    metadataStore = _ControllableDocumentMetadataStore(database);
    ids = ['document-a', 'document-b', 'document-c'];
    now = DateTime.utc(2026, 7, 16, 10);
    fileStore = _ControllableDocumentFileStore(
      IoDocumentFileStore(rootDirectory: root),
    );
    repository = LocalDocumentRepository(
      metadataStore: metadataStore,
      fileStore: fileStore,
      idGenerator: () => ids.removeAt(0),
      clock: () => now,
    );
  });

  tearDown(() async {
    await repository.close();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  test('normalizes traversal names and opens the internal copy', () async {
    final externalDirectory = await Directory.systemTemp.createTemp(
      'markspeak-external-',
    );
    addTearDown(() async {
      if (await externalDirectory.exists()) {
        await externalDirectory.delete(recursive: true);
      }
    });
    final external = File(p.join(externalDirectory.path, 'source.md'));
    await external.writeAsString('# 내부 복사본');

    final imported = await repository.importSource(
      FileDocumentImportSource(
        path: external.path,
        displayName: r'../../private\note.md',
        declaredSizeBytes: await external.length(),
      ),
    );

    expect(imported.alreadyImported, isFalse);
    expect(imported.document.displayName, 'note.md');
    expect(imported.document.localPath, 'documents/document-a.md');
    await external.delete();

    final opened = await repository.openDocument(imported.document.id);
    expect(opened.markdown, '# 내부 복사본');
    expect(opened.document.encoding, 'utf-8');
  });

  test('document timestamps match persisted UTC millisecond values', () async {
    now = DateTime.utc(2026, 7, 16, 10, 0, 0, 123, 456);
    final importedAt = DateTime.utc(2026, 7, 16, 10, 0, 0, 123);

    final imported = await repository.importSource(
      _MemoryDocumentSource.text('first.md', '시각 정밀도'),
    );

    expect(imported.document.importedAt, importedAt);
    expect(imported.document.importedAt.isUtc, isTrue);
    expect(imported.document.lastOpenedAt, importedAt);
    expect(imported.document.lastOpenedAt.isUtc, isTrue);
    var persisted = (await repository.listDocuments()).single;
    expect(persisted.importedAt, imported.document.importedAt);
    expect(persisted.lastOpenedAt, imported.document.lastOpenedAt);

    now = DateTime.utc(2026, 7, 16, 11, 0, 0, 234, 567);
    final duplicateOpenedAt = DateTime.utc(2026, 7, 16, 11, 0, 0, 234);
    final duplicate = await repository.importSource(
      _MemoryDocumentSource.text('duplicate.md', '시각 정밀도'),
    );

    expect(duplicate.alreadyImported, isTrue);
    expect(duplicate.document.importedAt, importedAt);
    expect(duplicate.document.lastOpenedAt, duplicateOpenedAt);
    expect(duplicate.document.lastOpenedAt.isUtc, isTrue);
    persisted = (await repository.listDocuments()).single;
    expect(persisted.importedAt, duplicate.document.importedAt);
    expect(persisted.lastOpenedAt, duplicate.document.lastOpenedAt);

    now = DateTime.utc(2026, 7, 16, 12, 0, 0, 345, 678);
    final openedAt = DateTime.utc(2026, 7, 16, 12, 0, 0, 345);
    final opened = await repository.openDocument(imported.document.id);

    expect(opened.document.importedAt, importedAt);
    expect(opened.document.lastOpenedAt, openedAt);
    expect(opened.document.lastOpenedAt.isUtc, isTrue);
    persisted = (await repository.listDocuments()).single;
    expect(persisted.importedAt, opened.document.importedAt);
    expect(persisted.lastOpenedAt, opened.document.lastOpenedAt);
  });

  test('same hash reuses the existing document and updates recency', () async {
    final first = await repository.importSource(
      _MemoryDocumentSource.text('first.md', '같은 내용'),
    );
    now = DateTime.utc(2026, 7, 16, 11);

    final duplicate = await repository.importSource(
      _MemoryDocumentSource.text('renamed.markdown', '같은 내용'),
    );

    expect(duplicate.alreadyImported, isTrue);
    expect(duplicate.document.id, first.document.id);
    expect(duplicate.document.displayName, 'first.md');
    expect(duplicate.document.lastOpenedAt, now);
    expect(await repository.listDocuments(), hasLength(1));
    expect(
      await Directory(p.join(root.path, 'documents'))
          .list()
          .where((entity) => entity is File && entity.path.endsWith('.md'))
          .length,
      1,
    );
  });

  test('reimport repairs a missing internal copy before reuse', () async {
    final first = await repository.importSource(
      _MemoryDocumentSource.text('first.md', '복구할 같은 내용'),
    );
    final internalCopy = File(
      p.joinAll([root.path, ...p.posix.split(first.document.localPath)]),
    );
    await internalCopy.delete();
    now = DateTime.utc(2026, 7, 16, 11);

    final duplicate = await repository.importSource(
      _MemoryDocumentSource.text('replacement.markdown', '복구할 같은 내용'),
    );

    expect(duplicate.alreadyImported, isTrue);
    expect(duplicate.document.id, first.document.id);
    expect(duplicate.document.lastOpenedAt, now);
    expect(await internalCopy.readAsString(), '복구할 같은 내용');
    expect(
      (await repository.openDocument(first.document.id)).markdown,
      '복구할 같은 내용',
    );
    expect(await repository.listDocuments(), hasLength(1));
  });

  test('reimport repairs a corrupt internal copy before reuse', () async {
    final first = await repository.importSource(
      _MemoryDocumentSource.text('first.md', '복구할 원래 내용'),
    );
    final progress = PlaybackProgress(
      documentId: first.document.id,
      segmentIndex: 2,
      segmentOffset: 4,
      completed: false,
      updatedAt: now,
    );
    await repository.save(progress);
    final internalCopy = File(
      p.joinAll([root.path, ...p.posix.split(first.document.localPath)]),
    );
    const corruptContent = '손상된 다른 내용';
    final corruptBytes = utf8.encode(corruptContent);
    expect(corruptBytes, hasLength(first.document.sizeBytes));
    await internalCopy.writeAsBytes(corruptBytes, flush: true);
    now = DateTime.utc(2026, 7, 16, 11);

    final duplicate = await repository.importSource(
      _MemoryDocumentSource.text('replacement.markdown', '복구할 원래 내용'),
    );

    expect(duplicate.alreadyImported, isTrue);
    expect(duplicate.document.id, first.document.id);
    expect(duplicate.document.lastOpenedAt, now);
    expect(await internalCopy.readAsString(), '복구할 원래 내용');
    final retainedProgress = await repository.loadProgress(first.document.id);
    expect(retainedProgress?.segmentIndex, progress.segmentIndex);
    expect(retainedProgress?.segmentOffset, progress.segmentOffset);
    expect(retainedProgress?.completed, progress.completed);
    expect(await repository.listDocuments(), hasLength(1));
  });

  test('failed corrupt-copy repair preserves prior state', () async {
    final first = await repository.importSource(
      _MemoryDocumentSource.text('first.md', '교체 실패 원래 내용'),
    );
    final progress = PlaybackProgress(
      documentId: first.document.id,
      segmentIndex: 1,
      segmentOffset: 3,
      completed: false,
      updatedAt: now,
    );
    await repository.save(progress);
    final internalCopy = File(
      p.joinAll([root.path, ...p.posix.split(first.document.localPath)]),
    );
    const corruptContent = '교체 실패 손상 내용';
    final corruptBytes = utf8.encode(corruptContent);
    expect(corruptBytes, hasLength(first.document.sizeBytes));
    await internalCopy.writeAsBytes(corruptBytes, flush: true);
    fileStore.failRestoreAtomically = true;
    now = DateTime.utc(2026, 7, 16, 11);

    await expectLater(
      repository.importSource(
        _MemoryDocumentSource.text('replacement.md', '교체 실패 원래 내용'),
      ),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'file_restore_failed',
        ),
      ),
    );

    expect(await internalCopy.readAsString(), corruptContent);
    final retained = (await repository.listDocuments()).single;
    expect(retained.id, first.document.id);
    expect(retained.lastOpenedAt, first.document.lastOpenedAt);
    final retainedProgress = await repository.loadProgress(first.document.id);
    expect(retainedProgress?.segmentIndex, progress.segmentIndex);
    expect(retainedProgress?.segmentOffset, progress.segmentOffset);
    expect(retainedProgress?.completed, progress.completed);
  });

  test('failed reimport repair does not advance document recency', () async {
    final first = await repository.importSource(
      _MemoryDocumentSource.text('first.md', '복구 실패 내용'),
    );
    final internalCopy = File(
      p.joinAll([root.path, ...p.posix.split(first.document.localPath)]),
    );
    await internalCopy.delete();
    fileStore.failRestoreAtomically = true;
    now = DateTime.utc(2026, 7, 16, 11);

    await expectLater(
      repository.importSource(
        _MemoryDocumentSource.text('replacement.md', '복구 실패 내용'),
      ),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'file_restore_failed',
        ),
      ),
    );

    final retained = (await repository.listDocuments()).single;
    expect(retained.id, first.document.id);
    expect(retained.lastOpenedAt, first.document.lastOpenedAt);
    expect(await internalCopy.exists(), isFalse);
  });

  test(
    'a recency write failure keeps a repaired copy and retries idempotently',
    () async {
      final first = await repository.importSource(
        _MemoryDocumentSource.text('first.md', '재시도 원래 내용'),
      );
      final progress = PlaybackProgress(
        documentId: first.document.id,
        segmentIndex: 2,
        segmentOffset: 5,
        completed: false,
        updatedAt: now,
      );
      await repository.save(progress);
      final internalCopy = File(
        p.joinAll([root.path, ...p.posix.split(first.document.localPath)]),
      );
      const corruptContent = '재시도 손상 내용';
      expect(utf8.encode(corruptContent), hasLength(first.document.sizeBytes));
      await internalCopy.writeAsString(corruptContent, flush: true);
      metadataStore.failUpdateLastOpenedAt = true;
      now = DateTime.utc(2026, 7, 16, 11);

      await expectLater(
        repository.importSource(
          _MemoryDocumentSource.text('retry.md', '재시도 원래 내용'),
        ),
        throwsA(
          isA<DocumentStorageFailure>().having(
            (failure) => failure.code,
            'code',
            'database_write_failed',
          ),
        ),
      );

      expect(await internalCopy.readAsString(), '재시도 원래 내용');
      expect(fileStore.restoreAtomicallyCalls, 1);
      expect(metadataStore.updateLastOpenedAtCalls, 1);
      final afterFailure = (await repository.listDocuments()).single;
      expect(afterFailure.lastOpenedAt, first.document.lastOpenedAt);
      final progressAfterFailure = await repository.loadProgress(
        first.document.id,
      );
      expect(progressAfterFailure?.segmentIndex, progress.segmentIndex);
      expect(progressAfterFailure?.segmentOffset, progress.segmentOffset);
      expect(progressAfterFailure?.completed, progress.completed);
      expect(progressAfterFailure?.updatedAt, progress.updatedAt);

      metadataStore.failUpdateLastOpenedAt = false;
      now = DateTime.utc(2026, 7, 16, 12);
      final retried = await repository.importSource(
        _MemoryDocumentSource.text('retry-again.md', '재시도 원래 내용'),
      );

      expect(retried.alreadyImported, isTrue);
      expect(retried.document.id, first.document.id);
      expect(retried.document.lastOpenedAt, now);
      expect(await internalCopy.readAsString(), '재시도 원래 내용');
      expect(fileStore.restoreAtomicallyCalls, 1);
      expect(metadataStore.updateLastOpenedAtCalls, 2);
      final afterRetry = (await repository.listDocuments()).single;
      expect(afterRetry.id, first.document.id);
      expect(afterRetry.lastOpenedAt, now);
      final progressAfterRetry = await repository.loadProgress(
        first.document.id,
      );
      expect(progressAfterRetry?.segmentIndex, progress.segmentIndex);
      expect(progressAfterRetry?.segmentOffset, progress.segmentOffset);
      expect(progressAfterRetry?.completed, progress.completed);
      expect(progressAfterRetry?.updatedAt, progress.updatedAt);
    },
  );

  test(
    'startup preserves a repaired copy after a recency write failure',
    () async {
      final first = await repository.importSource(
        _MemoryDocumentSource.text('first.md', '재개방 원래 내용'),
      );
      final progress = PlaybackProgress(
        documentId: first.document.id,
        segmentIndex: 3,
        segmentOffset: 1,
        completed: false,
        updatedAt: now,
      );
      await repository.save(progress);
      final internalCopy = File(
        p.joinAll([root.path, ...p.posix.split(first.document.localPath)]),
      );
      const corruptContent = '재개방 손상 내용';
      expect(utf8.encode(corruptContent), hasLength(first.document.sizeBytes));
      await internalCopy.writeAsString(corruptContent, flush: true);
      metadataStore.failUpdateLastOpenedAt = true;

      await expectLater(
        repository.importSource(
          _MemoryDocumentSource.text('retry.md', '재개방 원래 내용'),
        ),
        throwsA(
          isA<DocumentStorageFailure>().having(
            (failure) => failure.code,
            'code',
            'database_write_failed',
          ),
        ),
      );
      expect(await internalCopy.readAsString(), '재개방 원래 내용');
      expect(fileStore.restoreAtomicallyCalls, 1);

      await repository.close();
      database = await DocumentDatabase.open(
        path: p.join(root.path, 'test.sqlite3'),
        factory: databaseFactoryFfi,
      );
      metadataStore = _ControllableDocumentMetadataStore(database);
      repository = await LocalDocumentRepository.open(
        metadataStore: metadataStore,
        fileStore: fileStore,
      );

      expect(await internalCopy.readAsString(), '재개방 원래 내용');
      expect(fileStore.restoreAtomicallyCalls, 1);
      final afterStartup = (await repository.listDocuments()).single;
      expect(afterStartup.id, first.document.id);
      expect(afterStartup.lastOpenedAt, first.document.lastOpenedAt);
      final progressAfterStartup = await repository.loadProgress(
        first.document.id,
      );
      expect(progressAfterStartup?.segmentIndex, progress.segmentIndex);
      expect(progressAfterStartup?.segmentOffset, progress.segmentOffset);
      expect(progressAfterStartup?.completed, progress.completed);
      expect(progressAfterStartup?.updatedAt, progress.updatedAt);

      final retried = await repository.importSource(
        _MemoryDocumentSource.text('retry-after-startup.md', '재개방 원래 내용'),
      );

      expect(retried.alreadyImported, isTrue);
      expect(retried.document.id, first.document.id);
      expect(fileStore.restoreAtomicallyCalls, 1);
      expect(metadataStore.updateLastOpenedAtCalls, 1);
      final afterRetry = (await repository.listDocuments()).single;
      expect(afterRetry.id, first.document.id);
      expect(afterRetry.lastOpenedAt, retried.document.lastOpenedAt);
      final progressAfterRetry = await repository.loadProgress(
        first.document.id,
      );
      expect(progressAfterRetry?.segmentIndex, progress.segmentIndex);
      expect(progressAfterRetry?.segmentOffset, progress.segmentOffset);
      expect(progressAfterRetry?.completed, progress.completed);
      expect(progressAfterRetry?.updatedAt, progress.updatedAt);
    },
  );

  test(
    'same name with different content creates separate internal files',
    () async {
      final first = await repository.importSource(
        _MemoryDocumentSource.text('notes.md', '첫 내용'),
      );
      final second = await repository.importSource(
        _MemoryDocumentSource.text('notes.md', '둘째 내용'),
      );

      expect(first.document.id, isNot(second.document.id));
      expect(first.document.localPath, isNot(second.document.localPath));
      expect(await repository.listDocuments(), hasLength(2));
      expect(
        (await repository.openDocument(first.document.id)).markdown,
        '첫 내용',
      );
      expect(
        (await repository.openDocument(second.document.id)).markdown,
        '둘째 내용',
      );
    },
  );

  test('documents are ordered by most recently opened', () async {
    final first = await repository.importSource(
      _MemoryDocumentSource.text('first.md', '첫 문서'),
    );
    now = DateTime.utc(2026, 7, 16, 11);
    final second = await repository.importSource(
      _MemoryDocumentSource.text('second.md', '둘째 문서'),
    );
    expect((await repository.listDocuments()).first.id, second.document.id);

    now = DateTime.utc(2026, 7, 16, 12);
    await repository.openDocument(first.document.id);

    expect((await repository.listDocuments()).first.id, first.document.id);
  });

  test('open returns the persisted playback progress', () async {
    final imported = await repository.importSource(
      _MemoryDocumentSource.text('progress.md', '진행 위치'),
    );
    final progress = PlaybackProgress(
      documentId: imported.document.id,
      segmentIndex: 3,
      segmentOffset: 7,
      completed: false,
      updatedAt: now,
    );
    await repository.save(progress);

    final opened = await repository.openDocument(imported.document.id);

    expect(opened.progress?.documentId, imported.document.id);
    expect(opened.progress?.segmentIndex, 3);
    expect(opened.progress?.segmentOffset, 7);
  });

  test('a progress read failure does not advance document recency', () async {
    final imported = await repository.importSource(
      _MemoryDocumentSource.text('progress-failure.md', '진행 조회 실패'),
    );
    final progress = PlaybackProgress(
      documentId: imported.document.id,
      segmentIndex: 3,
      segmentOffset: 7,
      completed: false,
      updatedAt: now,
    );
    await repository.save(progress);
    metadataStore.failLoadProgress = true;
    now = DateTime.utc(2026, 7, 16, 11);

    await expectLater(
      repository.openDocument(imported.document.id),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'metadata_progress_read_failed',
        ),
      ),
    );

    expect(metadataStore.updateLastOpenedAtCalls, 0);
    final retained = (await repository.listDocuments()).single;
    expect(retained.lastOpenedAt, imported.document.lastOpenedAt);
    expect(
      await fileStore.lengthIfExists(imported.document.localPath),
      imported.document.sizeBytes,
    );
    final retainedProgress = await database.loadProgress(imported.document.id);
    expect(retainedProgress?.segmentIndex, progress.segmentIndex);
    expect(retainedProgress?.segmentOffset, progress.segmentOffset);
  });

  test('missing documents fail with a stable not-found error', () async {
    await expectLater(
      repository.openDocument('missing'),
      throwsA(isA<DocumentNotFoundFailure>()),
    );
    await expectLater(
      repository.deleteDocument('missing'),
      throwsA(isA<DocumentNotFoundFailure>()),
    );
  });

  test(
    'a missing internal copy fails as corrupt without deleting metadata',
    () async {
      final imported = await repository.importSource(
        _MemoryDocumentSource.text('missing-copy.md', '본문'),
      );
      await File(
        p.joinAll([root.path, ...p.posix.split(imported.document.localPath)]),
      ).delete();

      await expectLater(
        repository.openDocument(imported.document.id),
        throwsA(
          isA<CorruptDocumentCopyFailure>().having(
            (failure) => failure.code,
            'code',
            'corrupt_document_copy',
          ),
        ),
      );
      expect(
        (await repository.listDocuments()).single.id,
        imported.document.id,
      );
    },
  );

  test('open rejects altered internal copies without mutating state', () async {
    final mutations = <String, List<int> Function(List<int>)>{
      'size.md': (bytes) => [...bytes, 0x21],
      'hash.md': (bytes) {
        final changed = List<int>.from(bytes);
        changed[0] = changed[0] == 0x61 ? 0x62 : 0x61;
        return changed;
      },
      'nul.md': (bytes) {
        final changed = List<int>.from(bytes);
        changed[0] = 0;
        return changed;
      },
    };
    final importedDocuments = <ImportedDocument>[];

    for (final mutation in mutations.entries) {
      final sourceBytes = utf8.encode('${mutation.key} 본문');
      final imported = await repository.importSource(
        _MemoryDocumentSource(
          mutation.key,
          sourceBytes,
          declaredSizeBytes: sourceBytes.length,
        ),
      );
      await repository.save(
        PlaybackProgress(
          documentId: imported.document.id,
          segmentIndex: 2,
          segmentOffset: 3,
          completed: false,
          updatedAt: now,
        ),
      );
      final internalCopy = File(
        p.joinAll([root.path, ...p.posix.split(imported.document.localPath)]),
      );
      await internalCopy.writeAsBytes(mutation.value(sourceBytes), flush: true);
      importedDocuments.add(imported);
    }
    now = DateTime.utc(2026, 7, 16, 11);

    for (final imported in importedDocuments) {
      await expectLater(
        repository.openDocument(imported.document.id),
        throwsA(isA<CorruptDocumentCopyFailure>()),
      );
      final progress = await repository.loadProgress(imported.document.id);
      expect(progress?.segmentIndex, 2);
      expect(progress?.segmentOffset, 3);
    }

    final retained = {
      for (final document in await repository.listDocuments())
        document.id: document,
    };
    for (final imported in importedDocuments) {
      expect(
        retained[imported.document.id]?.lastOpenedAt,
        imported.document.lastOpenedAt,
      );
      expect(
        await File(
          p.joinAll([root.path, ...p.posix.split(imported.document.localPath)]),
        ).exists(),
        isTrue,
      );
    }
    expect(fileStore.readCalls, 2);
  });

  test(
    'open rejects an oversized internal copy before reading bytes',
    () async {
      final imported = await repository.importSource(
        _MemoryDocumentSource.text('oversized-copy.md', 'safe'),
      );
      final internalCopy = File(
        p.joinAll([root.path, ...p.posix.split(imported.document.localPath)]),
      );
      await internalCopy.writeAsBytes(
        List<int>.filled(repository.maximumFileBytes + 1, 0x61),
        flush: true,
      );
      now = DateTime.utc(2026, 7, 16, 11);

      await expectLater(
        repository.openDocument(imported.document.id),
        throwsA(isA<CorruptDocumentCopyFailure>()),
      );

      expect(fileStore.readCalls, 0);
      expect(await internalCopy.length(), repository.maximumFileBytes + 1);
      final retained = (await repository.listDocuments()).single;
      expect(retained.id, imported.document.id);
      expect(retained.lastOpenedAt, imported.document.lastOpenedAt);
    },
  );

  test('open bounds reads when a copy grows after size preflight', () async {
    final sourceBytes = utf8.encode('safe');
    final imported = await repository.importSource(
      _MemoryDocumentSource(
        'growing-copy.md',
        sourceBytes,
        declaredSizeBytes: sourceBytes.length,
      ),
    );
    final progress = PlaybackProgress(
      documentId: imported.document.id,
      segmentIndex: 2,
      segmentOffset: 3,
      completed: false,
      updatedAt: now,
    );
    await repository.save(progress);
    final internalCopy = File(
      p.joinAll([root.path, ...p.posix.split(imported.document.localPath)]),
    );
    fileStore.afterLengthCheck = (_) async {
      await internalCopy.writeAsBytes([...sourceBytes, 0x21], flush: true);
    };
    now = DateTime.utc(2026, 7, 16, 11);

    await expectLater(
      repository.openDocument(imported.document.id),
      throwsA(isA<CorruptDocumentCopyFailure>()),
    );

    expect(fileStore.readCalls, 1);
    expect(await internalCopy.length(), sourceBytes.length + 1);
    final retained = (await repository.listDocuments()).single;
    expect(retained.lastOpenedAt, imported.document.lastOpenedAt);
    final retainedProgress = await repository.loadProgress(
      imported.document.id,
    );
    expect(retainedProgress?.segmentIndex, progress.segmentIndex);
    expect(retainedProgress?.segmentOffset, progress.segmentOffset);
  });

  test(
    'delete removes local metadata and progress but not the source',
    () async {
      final externalDirectory = await Directory.systemTemp.createTemp(
        'markspeak-external-',
      );
      addTearDown(() async {
        if (await externalDirectory.exists()) {
          await externalDirectory.delete(recursive: true);
        }
      });
      final external = File(p.join(externalDirectory.path, 'keep.md'));
      await external.writeAsString('외부 원본');
      final imported = await repository.importSource(
        FileDocumentImportSource(
          path: external.path,
          displayName: 'keep.md',
          declaredSizeBytes: await external.length(),
        ),
      );
      await repository.save(
        PlaybackProgress(
          documentId: imported.document.id,
          segmentIndex: 2,
          segmentOffset: 0,
          completed: false,
          updatedAt: now,
        ),
      );

      await repository.deleteDocument(imported.document.id);

      expect(await external.exists(), isTrue);
      expect(await repository.listDocuments(), isEmpty);
      expect(await repository.loadProgress(imported.document.id), isNull);
      expect(
        await File(p.join(root.path, 'documents', 'document-a.md')).exists(),
        isFalse,
      );
    },
  );

  test('recovery restores a staged file when metadata still exists', () async {
    final imported = await repository.importSource(
      _MemoryDocumentSource.text('restore-after-crash.md', '복구할 본문'),
    );
    final fileStore = IoDocumentFileStore(rootDirectory: root);
    await fileStore.stageDelete(imported.document.localPath);

    await repository.recoverInterruptedDeletions();

    expect(
      await fileStore.lengthIfExists(imported.document.localPath),
      imported.document.sizeBytes,
    );
    expect(
      (await repository.openDocument(imported.document.id)).markdown,
      '복구할 본문',
    );
    expect(await fileStore.listStagedDeletions(), isEmpty);
  });

  test(
    'recovery removes a staged file when metadata is already gone',
    () async {
      final imported = await repository.importSource(
        _MemoryDocumentSource.text('finish-after-crash.md', '삭제할 본문'),
      );
      final fileStore = IoDocumentFileStore(rootDirectory: root);
      await fileStore.stageDelete(imported.document.localPath);
      await database.deleteDocument(imported.document.id);

      await repository.recoverInterruptedDeletions();

      expect(
        await fileStore.lengthIfExists(imported.document.localPath),
        isNull,
      );
      expect(await fileStore.listStagedDeletions(), isEmpty);
      expect(await repository.listDocuments(), isEmpty);
    },
  );

  test(
    'recovery removes interrupted imports and keeps metadata files',
    () async {
      final imported = await repository.importSource(
        _MemoryDocumentSource.text('retained.md', '유지할 본문'),
      );
      await fileStore.writeAtomically(
        'documents/orphan.md',
        utf8.encode('metadata 없는 완성본'),
      );
      await fileStore.writeAtomically(
        'documents/interrupted.md.part',
        utf8.encode('중단된 임시 파일'),
      );

      await repository.recoverInterruptedImports();

      expect(
        await fileStore.lengthIfExists(imported.document.localPath),
        imported.document.sizeBytes,
      );
      expect(await fileStore.lengthIfExists('documents/orphan.md'), isNull);
      expect(
        await fileStore.lengthIfExists('documents/interrupted.md.part'),
        isNull,
      );
      expect(await fileStore.listStagedDeletions(), isEmpty);
      expect(
        (await repository.openDocument(imported.document.id)).markdown,
        '유지할 본문',
      );
    },
  );

  test('startup recovers a part file retained after cleanup failure', () async {
    await repository.close();
    final path = p.join(root.path, 'test.sqlite3');
    database = await DocumentDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    final failingFileStore = IoDocumentFileStore(
      rootDirectory: root,
      moveFile: (source, destination) async {
        throw FileSystemException('simulated move failure', destination);
      },
      cleanupTemporaryFile: (file) async {
        throw FileSystemException('simulated cleanup failure', file.path);
      },
    );
    repository = LocalDocumentRepository(
      metadataStore: database,
      fileStore: failingFileStore,
      idGenerator: () => 'cleanup-id',
      clock: () => now,
    );

    await expectLater(
      repository.importSource(
        _MemoryDocumentSource.text('cleanup.md', '복구할 임시 파일'),
      ),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'file_write_failed',
        ),
      ),
    );
    final temporary = File(
      p.join(root.path, 'documents', 'cleanup-id.md.part'),
    );
    expect(await temporary.exists(), isTrue);
    expect(await repository.listDocuments(), isEmpty);

    await repository.close();
    database = await DocumentDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    repository = await LocalDocumentRepository.open(
      metadataStore: database,
      fileStore: IoDocumentFileStore(rootDirectory: root),
    );

    expect(await temporary.exists(), isFalse);
    expect(await repository.listDocuments(), isEmpty);
  });

  test('corrupt metadata aborts recovery without deleting its file', () async {
    final imported = await repository.importSource(
      _MemoryDocumentSource.text('corrupt.md', '보존할 내부 복사본'),
    );
    await repository.close();
    final path = p.join(root.path, 'test.sqlite3');
    final rawDatabase = await databaseFactoryFfi.openDatabase(path);
    await rawDatabase.update(
      'documents',
      {'size_bytes': -1},
      where: 'id = ?',
      whereArgs: [imported.document.id],
    );
    await rawDatabase.close();
    database = await DocumentDatabase.open(
      path: path,
      factory: databaseFactoryFfi,
    );
    repository = LocalDocumentRepository(
      metadataStore: database,
      fileStore: fileStore,
      idGenerator: () => ids.removeAt(0),
      clock: () => now,
    );

    await expectLater(
      repository.recoverInterruptedImports(),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'database_corrupt_document',
        ),
      ),
    );

    expect(
      await fileStore.lengthIfExists(imported.document.localPath),
      imported.document.sizeBytes,
    );
  });

  test('rejects unsupported extensions without creating storage', () async {
    await expectLater(
      repository.importSource(_MemoryDocumentSource.text('notes.txt', 'text')),
      throwsA(isA<UnsupportedDocumentFailure>()),
    );

    expect(await repository.listDocuments(), isEmpty);
    expect(await Directory(p.join(root.path, 'documents')).exists(), isFalse);
  });

  test('rejects invalid UTF-8 and NUL bytes', () async {
    await expectLater(
      repository.importSource(
        _MemoryDocumentSource('invalid.md', const [0xC3, 0x28]),
      ),
      throwsA(isA<InvalidDocumentEncodingFailure>()),
    );
    await expectLater(
      repository.importSource(
        _MemoryDocumentSource('nul.md', const [0x41, 0x00, 0x42]),
      ),
      throwsA(isA<InvalidDocumentContentFailure>()),
    );

    expect(await repository.listDocuments(), isEmpty);
  });

  test('accepts an empty Markdown file and rejects a negative size', () async {
    final imported = await repository.importSource(
      const _MemoryDocumentSource('empty.md', [], declaredSizeBytes: 0),
    );
    expect((await repository.openDocument(imported.document.id)).markdown, '');

    await expectLater(
      repository.importSource(
        const _MemoryDocumentSource('negative.md', [], declaredSizeBytes: -1),
      ),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'source_size_invalid',
        ),
      ),
    );
  });

  test('enforces declared and streamed byte limits', () async {
    await repository.close();
    repository = LocalDocumentRepository(
      metadataStore: database,
      fileStore: IoDocumentFileStore(rootDirectory: root),
      idGenerator: () => ids.removeAt(0),
      clock: () => now,
      maximumFileBytes: 5,
    );

    await expectLater(
      repository.importSource(
        _MemoryDocumentSource('declared.md', const [1], declaredSizeBytes: 6),
      ),
      throwsA(
        isA<DocumentTooLargeFailure>().having(
          (failure) => failure.actualBytes,
          'actualBytes',
          6,
        ),
      ),
    );
    await expectLater(
      repository.importSource(
        _MemoryDocumentSource(
          'streamed.md',
          utf8.encode('123456'),
          declaredSizeBytes: null,
          chunkSize: 2,
        ),
      ),
      throwsA(isA<DocumentTooLargeFailure>()),
    );
  });

  test('a source stream failure creates no row or temporary file', () async {
    await expectLater(
      repository.importSource(const _FailingDocumentSource()),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'source_read_failed',
        ),
      ),
    );

    expect(await repository.listDocuments(), isEmpty);
    expect(await Directory(p.join(root.path, 'documents')).exists(), isFalse);
  });

  test('metadata insertion failure removes the newly copied file', () async {
    await repository.close();
    repository = LocalDocumentRepository(
      metadataStore: const _FailingMetadataStore(failInsert: true),
      fileStore: IoDocumentFileStore(rootDirectory: root),
      idGenerator: () => 'rollback-id',
      clock: () => now,
    );

    await expectLater(
      repository.importSource(_MemoryDocumentSource.text('rollback.md', '본문')),
      throwsA(isA<DocumentStorageFailure>()),
    );

    expect(
      await File(p.join(root.path, 'documents', 'rollback-id.md')).exists(),
      isFalse,
    );
  });

  test('metadata deletion failure restores the staged local file', () async {
    final document = Document(
      id: 'restore-id',
      displayName: 'restore.md',
      localPath: 'documents/restore-id.md',
      contentHash: 'hash',
      sizeBytes: 4,
      importedAt: now,
      lastOpenedAt: now,
    );
    await repository.close();
    final fileStore = IoDocumentFileStore(rootDirectory: root);
    await fileStore.writeAtomically(document.localPath, utf8.encode('복원'));
    repository = LocalDocumentRepository(
      metadataStore: _FailingMetadataStore(
        document: document,
        failDelete: true,
      ),
      fileStore: fileStore,
      idGenerator: () => 'unused',
      clock: () => now,
    );

    await expectLater(
      repository.deleteDocument(document.id),
      throwsA(isA<DocumentStorageFailure>()),
    );

    expect(await fileStore.lengthIfExists(document.localPath), isNotNull);
  });

  test('file cleanup failure keeps the logical deletion recoverable', () async {
    final imported = await repository.importSource(
      _MemoryDocumentSource.text('deferred-cleanup.md', '나중에 정리'),
    );
    fileStore.failCommitDelete = true;

    await repository.deleteDocument(imported.document.id);

    expect(await repository.listDocuments(), isEmpty);
    expect(await fileStore.lengthIfExists(imported.document.localPath), isNull);
    expect(await fileStore.listStagedDeletions(), hasLength(1));

    fileStore.failCommitDelete = false;
    await repository.recoverInterruptedDeletions();

    expect(await fileStore.listStagedDeletions(), isEmpty);
  });

  test('open completes startup recovery before returning', () async {
    final startupRoot = Directory(p.join(root.path, 'startup-success'));
    final orphan = File(
      p.join(startupRoot.path, 'documents', 'orphan-id.md.part'),
    );
    await orphan.create(recursive: true);
    final metadataStore = _StartupMetadataStore();

    final initialized = await LocalDocumentRepository.open(
      metadataStore: metadataStore,
      fileStore: IoDocumentFileStore(rootDirectory: startupRoot),
    );

    expect(await orphan.exists(), isFalse);
    expect(await initialized.listDocuments(), isEmpty);
    await initialized.close();
    expect(metadataStore.closeCalls, 1);
  });

  test('open preserves recovery errors when cleanup close fails', () async {
    final metadataStore = _StartupMetadataStore(
      recoveryFailure: const DocumentStorageFailure('startup_recovery_failed'),
      closeFailuresRemaining: 2,
    );

    await expectLater(
      LocalDocumentRepository.open(
        metadataStore: metadataStore,
        fileStore: IoDocumentFileStore(
          rootDirectory: Directory(p.join(root.path, 'startup-failure')),
        ),
      ),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'startup_recovery_failed',
        ),
      ),
    );

    expect(metadataStore.closeCalls, 2);
  });

  test(
    'failed metadata close can be retried without reopening access',
    () async {
      await repository.close();
      final metadataStore = _RetryableCloseMetadataStore();
      repository = LocalDocumentRepository(
        metadataStore: metadataStore,
        fileStore: fileStore,
        idGenerator: () => 'unused',
        clock: () => now,
      );

      await expectLater(
        repository.close(),
        throwsA(
          isA<DocumentStorageFailure>().having(
            (failure) => failure.code,
            'code',
            'metadata_close_failed',
          ),
        ),
      );
      expect(metadataStore.closeCalls, 1);
      await expectLater(
        repository.listDocuments(),
        throwsA(
          isA<DocumentStorageFailure>().having(
            (failure) => failure.code,
            'code',
            'repository_closed',
          ),
        ),
      );

      metadataStore.failClose = false;
      await repository.close();
      await repository.close();
      expect(metadataStore.closeCalls, 2);
    },
  );
}

final class _StartupMetadataStore implements DocumentMetadataStore {
  _StartupMetadataStore({
    this.recoveryFailure,
    this.closeFailuresRemaining = 0,
  });

  final DocumentStorageFailure? recoveryFailure;
  int closeFailuresRemaining;
  int closeCalls = 0;

  @override
  Future<void> close() async {
    closeCalls++;
    if (closeFailuresRemaining > 0) {
      closeFailuresRemaining--;
      throw const DocumentStorageFailure('metadata_close_failed');
    }
  }

  @override
  Future<List<Document>> listDocuments() async {
    if (recoveryFailure case final failure?) {
      throw failure;
    }
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _RetryableCloseMetadataStore implements DocumentMetadataStore {
  bool failClose = true;
  int closeCalls = 0;

  @override
  Future<void> close() async {
    closeCalls++;
    if (failClose) {
      throw const DocumentStorageFailure('metadata_close_failed');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _ControllableDocumentMetadataStore
    implements DocumentMetadataStore {
  _ControllableDocumentMetadataStore(this._delegate);

  final DocumentMetadataStore _delegate;
  bool failLoadProgress = false;
  bool failUpdateLastOpenedAt = false;
  int updateLastOpenedAtCalls = 0;

  @override
  Future<void> close() => _delegate.close();

  @override
  Future<void> deleteDocument(String documentId) {
    return _delegate.deleteDocument(documentId);
  }

  @override
  Future<Document?> findDocumentByContentHash(String contentHash) {
    return _delegate.findDocumentByContentHash(contentHash);
  }

  @override
  Future<Document?> findDocumentById(String documentId) {
    return _delegate.findDocumentById(documentId);
  }

  @override
  Future<void> insertDocument(Document document) {
    return _delegate.insertDocument(document);
  }

  @override
  Future<List<Document>> listDocuments() => _delegate.listDocuments();

  @override
  Future<PlaybackProgress?> loadProgress(String documentId) {
    if (failLoadProgress) {
      throw const DocumentStorageFailure('metadata_progress_read_failed');
    }
    return _delegate.loadProgress(documentId);
  }

  @override
  Future<void> saveProgress(PlaybackProgress progress) {
    return _delegate.saveProgress(progress);
  }

  @override
  Future<void> updateLastOpenedAt(String documentId, DateTime value) {
    updateLastOpenedAtCalls++;
    if (failUpdateLastOpenedAt) {
      throw const DocumentStorageFailure('database_write_failed');
    }
    return _delegate.updateLastOpenedAt(documentId, value);
  }
}

final class _ControllableDocumentFileStore implements DocumentFileStore {
  _ControllableDocumentFileStore(this._delegate);

  final DocumentFileStore _delegate;
  bool failCommitDelete = false;
  bool failRestoreAtomically = false;
  bool failWriteAtomically = false;
  int readCalls = 0;
  int restoreAtomicallyCalls = 0;
  Future<void> Function(String relativePath)? afterLengthCheck;

  @override
  Future<void> commitDelete(StagedDocumentDeletion deletion) {
    if (failCommitDelete) {
      throw const DocumentStorageFailure('file_delete_commit_failed');
    }
    return _delegate.commitDelete(deletion);
  }

  @override
  Future<List<StagedDocumentDeletion>> listStagedDeletions() {
    return _delegate.listStagedDeletions();
  }

  @override
  Future<List<String>> listDocumentImportArtifacts() {
    return _delegate.listDocumentImportArtifacts();
  }

  @override
  Future<int?> lengthIfExists(String relativePath) async {
    final length = await _delegate.lengthIfExists(relativePath);
    final callback = afterLengthCheck;
    afterLengthCheck = null;
    if (callback != null) {
      await callback(relativePath);
    }
    return length;
  }

  @override
  Future<List<int>> readBounded(
    String relativePath, {
    required int maximumBytes,
  }) {
    readCalls++;
    return _delegate.readBounded(relativePath, maximumBytes: maximumBytes);
  }

  @override
  Future<void> restoreAtomically(String relativePath, List<int> bytes) {
    restoreAtomicallyCalls++;
    if (failRestoreAtomically) {
      throw const DocumentStorageFailure('file_restore_failed');
    }
    return _delegate.restoreAtomically(relativePath, bytes);
  }

  @override
  Future<void> rollbackDelete(StagedDocumentDeletion deletion) {
    return _delegate.rollbackDelete(deletion);
  }

  @override
  Future<StagedDocumentDeletion> stageDelete(String relativePath) {
    return _delegate.stageDelete(relativePath);
  }

  @override
  Future<void> writeAtomically(String relativePath, List<int> bytes) {
    if (failWriteAtomically) {
      throw const DocumentStorageFailure('file_write_failed');
    }
    return _delegate.writeAtomically(relativePath, bytes);
  }
}

final class _MemoryDocumentSource implements DocumentImportSource {
  const _MemoryDocumentSource(
    this.displayName,
    this.bytes, {
    this.declaredSizeBytes,
    this.chunkSize,
  });

  factory _MemoryDocumentSource.text(String name, String value) {
    final bytes = utf8.encode(value);
    return _MemoryDocumentSource(name, bytes, declaredSizeBytes: bytes.length);
  }

  @override
  final String displayName;
  final List<int> bytes;

  @override
  final int? declaredSizeBytes;

  final int? chunkSize;

  @override
  Stream<List<int>> openRead() async* {
    final size = chunkSize ?? bytes.length;
    if (bytes.isEmpty) {
      yield const [];
      return;
    }
    for (var offset = 0; offset < bytes.length; offset += size) {
      final end = offset + size < bytes.length ? offset + size : bytes.length;
      yield bytes.sublist(offset, end);
    }
  }
}

final class _FailingDocumentSource implements DocumentImportSource {
  const _FailingDocumentSource();

  @override
  int? get declaredSizeBytes => null;

  @override
  String get displayName => 'failing.md';

  @override
  Stream<List<int>> openRead() async* {
    yield utf8.encode('partial');
    throw StateError('simulated source failure');
  }
}

final class _FailingMetadataStore implements DocumentMetadataStore {
  const _FailingMetadataStore({
    this.document,
    this.failInsert = false,
    this.failDelete = false,
  });

  final Document? document;
  final bool failInsert;
  final bool failDelete;

  @override
  Future<void> close() async {}

  @override
  Future<void> deleteDocument(String documentId) async {
    if (failDelete) {
      throw StateError('simulated delete failure');
    }
  }

  @override
  Future<Document?> findDocumentByContentHash(String contentHash) async => null;

  @override
  Future<Document?> findDocumentById(String documentId) async => document;

  @override
  Future<void> insertDocument(Document document) async {
    if (failInsert) {
      throw StateError('simulated insert failure');
    }
  }

  @override
  Future<List<Document>> listDocuments() async => const [];

  @override
  Future<PlaybackProgress?> loadProgress(String documentId) async => null;

  @override
  Future<void> saveProgress(PlaybackProgress progress) async {}

  @override
  Future<void> updateLastOpenedAt(String documentId, DateTime value) async {}
}
