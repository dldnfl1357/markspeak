import '../domain/document.dart';
import '../domain/document_import_source.dart';
import '../domain/document_repository.dart';

abstract interface class DocumentPicker {
  Future<DocumentImportSource?> pickMarkdownDocument();
}

final class ImportDocument {
  factory ImportDocument({
    required DocumentPicker picker,
    required DocumentRepository repository,
  }) => ImportDocument._(picker, repository);

  const ImportDocument._(this._picker, this._repository);

  final DocumentPicker _picker;
  final DocumentRepository _repository;

  Future<ImportedDocument?> call() async {
    final source = await _picker.pickMarkdownDocument();
    if (source == null) {
      return null;
    }
    return _repository.importSource(source);
  }
}
