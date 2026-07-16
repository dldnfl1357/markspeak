import 'package:file_selector/file_selector.dart';

import '../application/import_document.dart';
import '../domain/document_failure.dart';
import '../domain/document_import_source.dart';

typedef SelectMarkdownFile = Future<XFile?> Function();

final class FileSelectorDocumentPicker implements DocumentPicker {
  FileSelectorDocumentPicker({SelectMarkdownFile? selectFile})
    : _selectFile = selectFile ?? _selectMarkdownFile;

  final SelectMarkdownFile _selectFile;

  static const List<XTypeGroup> acceptedTypeGroups = [
    XTypeGroup(
      label: 'Markdown',
      extensions: ['md', 'markdown'],
      mimeTypes: ['text/markdown', 'text/plain'],
      uniformTypeIdentifiers: [
        'net.daringfireball.markdown',
        'public.plain-text',
      ],
    ),
  ];

  @override
  Future<DocumentImportSource?> pickMarkdownDocument() async {
    try {
      final selected = await _selectFile();
      if (selected == null) {
        return null;
      }
      return _SelectedDocumentSource(
        selected,
        declaredSizeBytes: await selected.length(),
      );
    } on DocumentFailure {
      rethrow;
    } catch (_) {
      throw const DocumentPickerFailure();
    }
  }

  static Future<XFile?> _selectMarkdownFile() {
    return openFile(acceptedTypeGroups: acceptedTypeGroups);
  }
}

final class _SelectedDocumentSource implements DocumentImportSource {
  const _SelectedDocumentSource(this._file, {required this.declaredSizeBytes});

  final XFile _file;

  @override
  String get displayName => _file.name;

  @override
  final int declaredSizeBytes;

  @override
  Stream<List<int>> openRead() => _file.openRead();
}
