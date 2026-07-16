abstract interface class DocumentImportSource {
  String get displayName;

  int? get declaredSizeBytes;

  Stream<List<int>> openRead();
}
