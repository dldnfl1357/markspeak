import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/document_failure.dart';
import 'document_storage_layout.dart';

typedef AtomicFileMove = Future<void> Function(File source, String destination);
typedef TemporaryFileCleanup = Future<void> Function(File file);

abstract interface class DocumentFileStore {
  static const readLimitExceededCode = 'file_read_limit_exceeded';

  Future<void> writeAtomically(String relativePath, List<int> bytes);

  Future<void> replaceAtomically(String relativePath, List<int> bytes);

  Future<List<int>> readBounded(
    String relativePath, {
    required int maximumBytes,
  });

  Future<bool> exists(String relativePath);

  Future<int?> lengthIfExists(String relativePath);

  Future<List<String>> listDocumentImportArtifacts();

  Future<List<StagedDocumentDeletion>> listStagedDeletions();

  Future<StagedDocumentDeletion> stageDelete(String relativePath);

  Future<void> commitDelete(StagedDocumentDeletion deletion);

  Future<void> rollbackDelete(StagedDocumentDeletion deletion);
}

final class StagedDocumentDeletion {
  const StagedDocumentDeletion({
    required this.originalRelativePath,
    required this.stagedRelativePath,
    required this.fileExisted,
  });

  final String originalRelativePath;
  final String stagedRelativePath;
  final bool fileExisted;
}

final class IoDocumentFileStore implements DocumentFileStore {
  factory IoDocumentFileStore({
    required Directory rootDirectory,
    AtomicFileMove? moveFile,
    TemporaryFileCleanup? cleanupTemporaryFile,
  }) {
    return IoDocumentFileStore._(
      rootDirectory,
      moveFile ?? _moveFile,
      cleanupTemporaryFile ?? _deleteIfPresent,
    );
  }

  const IoDocumentFileStore._(
    this._rootDirectory,
    this._moveFileOperation,
    this._temporaryFileCleanupOperation,
  );

  final Directory _rootDirectory;
  final AtomicFileMove _moveFileOperation;
  final TemporaryFileCleanup _temporaryFileCleanupOperation;

  static Future<IoDocumentFileStore> inApplicationSupportDirectory() async {
    final directory = await getApplicationSupportDirectory();
    return IoDocumentFileStore(rootDirectory: directory);
  }

  @override
  Future<void> writeAtomically(String relativePath, List<int> bytes) {
    return _writeAtomically(
      relativePath,
      bytes,
      replaceExisting: false,
      failureCode: 'file_write_failed',
    );
  }

  @override
  Future<void> replaceAtomically(String relativePath, List<int> bytes) {
    return _writeAtomically(
      relativePath,
      bytes,
      replaceExisting: true,
      failureCode: 'file_replace_failed',
    );
  }

  Future<void> _writeAtomically(
    String relativePath,
    List<int> bytes, {
    required bool replaceExisting,
    required String failureCode,
  }) async {
    File? temporary;
    try {
      final destination = File(await _resolve(relativePath));
      temporary = File(await _resolve('$relativePath.part'));
      await destination.parent.create(recursive: true);
      if (await Directory(destination.path).exists()) {
        throw const DocumentStorageFailure('file_collision');
      }
      final destinationExists = await destination.exists();
      if (replaceExisting && !destinationExists) {
        throw const DocumentStorageFailure('file_replace_missing');
      }
      if (!replaceExisting && destinationExists) {
        throw const DocumentStorageFailure('file_collision');
      }
      if (await temporary.exists()) {
        await _temporaryFileCleanupOperation(temporary);
      }
      await temporary.writeAsBytes(bytes, flush: true);
      await _moveFileOperation(temporary, destination.path);
    } on DocumentFailure {
      await _cleanupTemporaryBestEffort(temporary);
      rethrow;
    } catch (_) {
      await _cleanupTemporaryBestEffort(temporary);
      throw DocumentStorageFailure(failureCode);
    }
  }

  Future<void> _cleanupTemporaryBestEffort(File? temporary) async {
    if (temporary == null) {
      return;
    }
    try {
      await _temporaryFileCleanupOperation(temporary);
    } catch (_) {
      // Managed .part files remain recoverable by repository startup.
    }
  }

  @override
  Future<List<int>> readBounded(
    String relativePath, {
    required int maximumBytes,
  }) async {
    if (maximumBytes < 0) {
      throw const DocumentStorageFailure('file_read_limit_invalid');
    }
    try {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in File(
        await _resolve(relativePath),
      ).openRead(0, maximumBytes + 1)) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.length > maximumBytes) {
        throw const DocumentStorageFailure(
          DocumentFileStore.readLimitExceededCode,
        );
      }
      return bytes;
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentStorageFailure('file_read_failed');
    }
  }

  @override
  Future<bool> exists(String relativePath) async {
    try {
      return File(await _resolve(relativePath)).exists();
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentStorageFailure('file_check_failed');
    }
  }

  @override
  Future<int?> lengthIfExists(String relativePath) async {
    try {
      final file = File(await _resolve(relativePath));
      if (!await file.exists()) {
        return null;
      }
      return await file.length();
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentStorageFailure('file_size_failed');
    }
  }

  @override
  Future<List<String>> listDocumentImportArtifacts() async {
    try {
      final documents = Directory(await _resolve('documents'));
      if (!await documents.exists()) {
        return const [];
      }
      final artifacts = <String>[];
      await for (final entity in documents.list(followLinks: false)) {
        if (entity is! File) {
          continue;
        }
        final name = p.basename(entity.path);
        if (DocumentStorageLayout.isImportArtifactName(name)) {
          artifacts.add(p.posix.join('documents', name));
        }
      }
      artifacts.sort();
      return List.unmodifiable(artifacts);
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentStorageFailure('file_import_recovery_list_failed');
    }
  }

  @override
  Future<List<StagedDocumentDeletion>> listStagedDeletions() async {
    try {
      final trash = Directory(await _resolve('.trash'));
      if (!await trash.exists()) {
        return const [];
      }
      final deletions = <StagedDocumentDeletion>[];
      await for (final entity in trash.list(followLinks: false)) {
        if (entity is! File) {
          continue;
        }
        final stagedName = p.basename(entity.path);
        if (!stagedName.endsWith('.deleted')) {
          continue;
        }
        final originalName = stagedName.substring(
          0,
          stagedName.length - '.deleted'.length,
        );
        if (originalName.isEmpty) {
          continue;
        }
        deletions.add(
          StagedDocumentDeletion(
            originalRelativePath: p.posix.join('documents', originalName),
            stagedRelativePath: p.posix.join('.trash', stagedName),
            fileExisted: true,
          ),
        );
      }
      deletions.sort(
        (left, right) =>
            left.stagedRelativePath.compareTo(right.stagedRelativePath),
      );
      return List.unmodifiable(deletions);
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentStorageFailure('file_recovery_list_failed');
    }
  }

  @override
  Future<StagedDocumentDeletion> stageDelete(String relativePath) async {
    final stagedRelativePath = p.posix.join(
      '.trash',
      '${p.posix.basename(relativePath)}.deleted',
    );
    try {
      final original = File(await _resolve(relativePath));
      final staged = File(await _resolve(stagedRelativePath));
      if (!await original.exists()) {
        return StagedDocumentDeletion(
          originalRelativePath: relativePath,
          stagedRelativePath: stagedRelativePath,
          fileExisted: false,
        );
      }
      await staged.parent.create(recursive: true);
      await _deleteIfPresent(staged);
      await original.rename(staged.path);
      return StagedDocumentDeletion(
        originalRelativePath: relativePath,
        stagedRelativePath: stagedRelativePath,
        fileExisted: true,
      );
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentStorageFailure('file_delete_stage_failed');
    }
  }

  @override
  Future<void> commitDelete(StagedDocumentDeletion deletion) async {
    if (!deletion.fileExisted) {
      return;
    }
    try {
      await _deleteIfPresent(File(await _resolve(deletion.stagedRelativePath)));
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentStorageFailure('file_delete_commit_failed');
    }
  }

  @override
  Future<void> rollbackDelete(StagedDocumentDeletion deletion) async {
    if (!deletion.fileExisted) {
      return;
    }
    try {
      final original = File(await _resolve(deletion.originalRelativePath));
      final staged = File(await _resolve(deletion.stagedRelativePath));
      if (!await staged.exists()) {
        throw const DocumentStorageFailure('file_delete_rollback_missing');
      }
      if (await original.exists() || await Directory(original.path).exists()) {
        throw const DocumentStorageFailure('file_delete_rollback_collision');
      }
      await original.parent.create(recursive: true);
      await staged.rename(original.path);
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentStorageFailure('file_delete_rollback_failed');
    }
  }

  Future<String> _resolve(String relativePath) async {
    final portablePath = relativePath.replaceAll('\\', '/');
    final normalized = p.posix.normalize(portablePath);
    if (normalized == '.' ||
        normalized == '..' ||
        p.posix.isAbsolute(normalized) ||
        normalized.startsWith('../')) {
      throw const DocumentStorageFailure('unsafe_local_path');
    }

    final root = p.absolute(_rootDirectory.path);
    final candidate = p.joinAll([root, ...p.posix.split(normalized)]);
    if (!p.isWithin(root, candidate)) {
      throw const DocumentStorageFailure('unsafe_local_path');
    }

    var current = root;
    for (final component in p.posix.split(normalized)) {
      current = p.join(current, component);
      final type = await FileSystemEntity.type(current, followLinks: false);
      if (type == FileSystemEntityType.link) {
        throw const DocumentStorageFailure('unsafe_local_path');
      }
    }
    return candidate;
  }

  static Future<void> _deleteIfPresent(File file) async {
    if (await file.exists()) {
      await file.delete();
    }
  }

  static Future<void> _moveFile(File source, String destination) async {
    await source.rename(destination);
  }
}
