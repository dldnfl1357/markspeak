abstract final class DocumentStorageLayout {
  static final RegExp _documentIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,80}$');

  static bool isValidDocumentId(String value) {
    return _documentIdPattern.hasMatch(value);
  }

  static String relativeDocumentPath(String documentId) {
    if (!isValidDocumentId(documentId)) {
      throw ArgumentError.value(documentId, 'documentId');
    }
    return 'documents/$documentId.md';
  }

  static String? documentIdFromRelativePath(String relativePath) {
    const prefix = 'documents/';
    if (!relativePath.startsWith(prefix) || !relativePath.endsWith('.md')) {
      return null;
    }
    final documentId = relativePath.substring(
      prefix.length,
      relativePath.length - '.md'.length,
    );
    if (!isValidDocumentId(documentId) ||
        relativePath != relativeDocumentPath(documentId)) {
      return null;
    }
    return documentId;
  }

  static bool isImportArtifactName(String name) {
    final completeName = name.endsWith('.part')
        ? name.substring(0, name.length - '.part'.length)
        : name;
    return documentIdFromRelativePath('documents/$completeName') != null;
  }
}
