import 'dart:io';

import '../domain/document_import_source.dart';

final class FileDocumentImportSource implements DocumentImportSource {
  const FileDocumentImportSource({
    required this.path,
    required this.displayName,
    this.declaredSizeBytes,
  });

  final String path;

  @override
  final String displayName;

  @override
  final int? declaredSizeBytes;

  @override
  Stream<List<int>> openRead() => File(path).openRead();
}
