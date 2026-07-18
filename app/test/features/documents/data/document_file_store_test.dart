import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/documents/data/document_file_store.dart';
import 'package:markdown_voice/features/documents/domain/document_failure.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late IoDocumentFileStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('markspeak-files-');
    store = IoDocumentFileStore(rootDirectory: root);
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  test('atomic write leaves only the final relative file', () async {
    await store.writeAtomically('documents/id.md', const [1, 2, 3]);

    expect(await store.readBounded('documents/id.md', maximumBytes: 3), [
      1,
      2,
      3,
    ]);
    expect(await store.lengthIfExists('documents/id.md'), 3);
    expect(await store.lengthIfExists('documents/missing.md'), isNull);
    expect(
      await File(p.join(root.path, 'documents', 'id.md.part')).exists(),
      isFalse,
    );
  });

  test('staged deletion can roll back or commit', () async {
    await store.writeAtomically('documents/id.md', const [1]);
    final firstDeletion = await store.stageDelete('documents/id.md');
    expect(await store.lengthIfExists('documents/id.md'), isNull);

    await store.rollbackDelete(firstDeletion);
    expect(await store.lengthIfExists('documents/id.md'), 1);

    final secondDeletion = await store.stageDelete('documents/id.md');
    await store.commitDelete(secondDeletion);
    expect(await store.lengthIfExists('documents/id.md'), isNull);
  });

  test(
    'lists recoverable staged deletions and ignores unrelated files',
    () async {
      await store.writeAtomically('documents/id.md', const [1]);
      await store.stageDelete('documents/id.md');
      final unrelated = File(p.join(root.path, '.trash', 'keep.txt'));
      await unrelated.writeAsBytes(const [2]);

      final deletions = await store.listStagedDeletions();

      expect(deletions, hasLength(1));
      expect(deletions.single.originalRelativePath, 'documents/id.md');
      expect(deletions.single.stagedRelativePath, '.trash/id.md.deleted');
      expect(await unrelated.exists(), isTrue);
    },
  );

  test('lists only managed document import artifacts', () async {
    await store.writeAtomically('documents/complete-id.md', const [1]);
    await store.writeAtomically('documents/partial-id.md.part', const [2]);
    await File(
      p.join(root.path, 'documents', 'notes.txt'),
    ).writeAsBytes(const [3]);
    await Directory(p.join(root.path, 'documents', 'nested.md')).create();
    final outside = await File(
      p.join(root.parent.path, '${p.basename(root.path)}-outside.md'),
    ).writeAsBytes(const [4]);
    addTearDown(() async {
      if (await outside.exists()) {
        await outside.delete();
      }
    });
    await Link(
      p.join(root.path, 'documents', 'linked-id.md'),
    ).create(outside.path);

    expect(await store.listDocumentImportArtifacts(), [
      'documents/complete-id.md',
      'documents/partial-id.md.part',
    ]);
  });

  test('rejects traversal and absolute paths outside app storage', () async {
    for (final unsafePath in [
      '../outside.md',
      r'..\outside.md',
      '/tmp/outside.md',
    ]) {
      await expectLater(
        store.writeAtomically(unsafePath, const [1]),
        _throwsUnsafeLocalPath(),
      );
    }
  });

  test('rejects writes through a symbolic-link directory', () async {
    final outside = await Directory.systemTemp.createTemp(
      'markspeak-files-outside-',
    );
    addTearDown(() async {
      if (await outside.exists()) {
        await outside.delete(recursive: true);
      }
    });
    await Link(
      p.join(root.path, 'documents'),
    ).create(outside.path, recursive: true);

    await expectLater(
      store.writeAtomically('documents/id.md', const [1, 2, 3]),
      _throwsUnsafeLocalPath(),
    );

    expect(await File(p.join(outside.path, 'id.md')).exists(), isFalse);
  });

  test('rejects reads and restoration through a symbolic-link file', () async {
    final outside = await File(
      p.join(root.parent.path, '${p.basename(root.path)}-outside.md'),
    ).writeAsBytes(const [9]);
    addTearDown(() async {
      if (await outside.exists()) {
        await outside.delete();
      }
    });
    final link = Link(p.join(root.path, 'documents', 'id.md'));
    await link.create(outside.path, recursive: true);

    await expectLater(
      store.readBounded('documents/id.md', maximumBytes: 3),
      _throwsUnsafeLocalPath(),
    );
    await expectLater(
      store.lengthIfExists('documents/id.md'),
      _throwsUnsafeLocalPath(),
    );
    await expectLater(
      store.restoreAtomically('documents/id.md', const [1, 2, 3]),
      _throwsUnsafeLocalPath(),
    );
    expect(await outside.readAsBytes(), [9]);
  });

  test('rejects deletion through a symbolic-link file', () async {
    final outside = await File(
      p.join(root.parent.path, '${p.basename(root.path)}-outside.md'),
    ).writeAsBytes(const [9]);
    addTearDown(() async {
      if (await outside.exists()) {
        await outside.delete();
      }
    });
    final link = Link(p.join(root.path, 'documents', 'id.md'));
    await link.create(outside.path, recursive: true);

    await expectLater(
      store.stageDelete('documents/id.md'),
      _throwsUnsafeLocalPath(),
    );

    expect(await outside.readAsBytes(), [9]);
  });

  test('rejects staging into a symbolic-link trash directory', () async {
    await store.writeAtomically('documents/id.md', const [1, 2, 3]);
    final outside = await Directory.systemTemp.createTemp(
      'markspeak-trash-outside-',
    );
    addTearDown(() async {
      if (await outside.exists()) {
        await outside.delete(recursive: true);
      }
    });
    await Link(p.join(root.path, '.trash')).create(outside.path);

    await expectLater(
      store.stageDelete('documents/id.md'),
      _throwsUnsafeLocalPath(),
    );

    expect(await store.readBounded('documents/id.md', maximumBytes: 3), [
      1,
      2,
      3,
    ]);
    expect(await File(p.join(outside.path, 'id.md.deleted')).exists(), isFalse);
  });

  test('a destination collision leaves no temporary file', () async {
    final destination = File(p.join(root.path, 'documents', 'id.md'));
    await destination.parent.create(recursive: true);
    await destination.writeAsBytes(const [9]);

    await expectLater(
      store.writeAtomically('documents/id.md', const [1, 2, 3]),
      throwsA(isA<DocumentStorageFailure>()),
    );

    expect(await destination.readAsBytes(), [9]);
    expect(await File('${destination.path}.part').exists(), isFalse);
  });

  test('atomic restoration creates a missing file', () async {
    await store.restoreAtomically('documents/id.md', const [4, 5]);

    expect(await store.readBounded('documents/id.md', maximumBytes: 2), [4, 5]);
    expect(
      await File(p.join(root.path, 'documents', 'id.md.part')).exists(),
      isFalse,
    );
  });

  test('atomic restoration swaps an existing file', () async {
    await store.writeAtomically('documents/id.md', const [1, 2, 3]);

    await store.restoreAtomically('documents/id.md', const [4, 5]);

    expect(await store.readBounded('documents/id.md', maximumBytes: 2), [4, 5]);
    expect(
      await File(p.join(root.path, 'documents', 'id.md.part')).exists(),
      isFalse,
    );
  });

  test('a restoration move failure preserves the existing file', () async {
    await store.writeAtomically('documents/id.md', const [1, 2, 3]);
    final failingStore = IoDocumentFileStore(
      rootDirectory: root,
      moveFile: (source, destination) async {
        expect(await source.readAsBytes(), [4, 5]);
        throw FileSystemException('simulated replace failure', destination);
      },
    );

    await expectLater(
      failingStore.restoreAtomically('documents/id.md', const [4, 5]),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'file_restore_failed',
        ),
      ),
    );

    expect(await store.readBounded('documents/id.md', maximumBytes: 3), [
      1,
      2,
      3,
    ]);
    expect(
      await File(p.join(root.path, 'documents', 'id.md.part')).exists(),
      isFalse,
    );
  });

  test(
    'a cleanup failure preserves the restoration error and destination',
    () async {
      await store.writeAtomically('documents/id.md', const [1, 2, 3]);
      final failingStore = IoDocumentFileStore(
        rootDirectory: root,
        moveFile: (source, destination) async {
          throw FileSystemException('simulated replace failure', destination);
        },
        cleanupTemporaryFile: (file) async {
          throw FileSystemException('simulated cleanup failure', file.path);
        },
      );

      await expectLater(
        failingStore.restoreAtomically('documents/id.md', const [4, 5]),
        throwsA(
          isA<DocumentStorageFailure>().having(
            (failure) => failure.code,
            'code',
            'file_restore_failed',
          ),
        ),
      );

      expect(await store.readBounded('documents/id.md', maximumBytes: 3), [
        1,
        2,
        3,
      ]);
      expect(
        await File(p.join(root.path, 'documents', 'id.md.part')).readAsBytes(),
        [4, 5],
      );
    },
  );

  test('a cleanup failure does not mask an app-owned move error', () async {
    final failingStore = IoDocumentFileStore(
      rootDirectory: root,
      moveFile: (source, destination) async {
        throw const DocumentStorageFailure('file_move_rejected');
      },
      cleanupTemporaryFile: (file) async {
        throw FileSystemException('simulated cleanup failure', file.path);
      },
    );

    await expectLater(
      failingStore.writeAtomically('documents/id.md', const [1, 2, 3]),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'file_move_rejected',
        ),
      ),
    );

    expect(
      await File(p.join(root.path, 'documents', 'id.md')).exists(),
      isFalse,
    );
    expect(
      await File(p.join(root.path, 'documents', 'id.md.part')).readAsBytes(),
      [1, 2, 3],
    );
  });

  test('a move failure removes the fully written temporary file', () async {
    final failingStore = IoDocumentFileStore(
      rootDirectory: root,
      moveFile: (source, destination) async {
        expect(await source.exists(), isTrue);
        throw FileSystemException('simulated move failure', destination);
      },
    );

    await expectLater(
      failingStore.writeAtomically('documents/id.md', const [1, 2, 3]),
      throwsA(
        isA<DocumentStorageFailure>().having(
          (failure) => failure.code,
          'code',
          'file_write_failed',
        ),
      ),
    );

    final destination = File(p.join(root.path, 'documents', 'id.md'));
    expect(await destination.exists(), isFalse);
    expect(await File('${destination.path}.part').exists(), isFalse);
  });

  test(
    'bounded read rejects content beyond the requested byte limit',
    () async {
      await store.writeAtomically('documents/id.md', const [1, 2, 3, 4]);

      await expectLater(
        store.readBounded('documents/id.md', maximumBytes: 3),
        throwsA(
          isA<DocumentStorageFailure>().having(
            (failure) => failure.code,
            'code',
            'file_read_limit_exceeded',
          ),
        ),
      );
    },
  );
}

Matcher _throwsUnsafeLocalPath() {
  return throwsA(
    isA<DocumentStorageFailure>().having(
      (failure) => failure.code,
      'code',
      'unsafe_local_path',
    ),
  );
}
