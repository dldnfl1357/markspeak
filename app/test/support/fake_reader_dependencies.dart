import 'package:markdown_voice/features/documents/application/import_document.dart';
import 'package:markdown_voice/features/documents/domain/document_import_source.dart';
import 'package:markdown_voice/features/settings/domain/reader_preferences.dart';

final class QueueDocumentPicker implements DocumentPicker {
  QueueDocumentPicker([List<DocumentImportSource?> sources = const []])
    : _sources = List.of(sources);

  final List<DocumentImportSource?> _sources;
  Future<void>? pickGate;
  int calls = 0;

  @override
  Future<DocumentImportSource?> pickMarkdownDocument() async {
    calls++;
    final gate = pickGate;
    if (gate != null) {
      await gate;
    }
    if (_sources.isEmpty) {
      return null;
    }
    return _sources.removeAt(0);
  }
}

final class MemoryReaderPreferencesStore implements ReaderPreferencesStore {
  MemoryReaderPreferencesStore([this.preferences = ReaderPreferences.defaults]);

  ReaderPreferences preferences;
  Object? loadError;
  Object? saveError;
  Future<void>? loadGate;
  Future<void>? saveGate;
  int loadCalls = 0;
  int saveCalls = 0;

  @override
  Future<ReaderPreferences> load() async {
    loadCalls++;
    final gate = loadGate;
    if (gate != null) {
      await gate;
    }
    if (loadError case final error?) {
      throw error;
    }
    return preferences;
  }

  @override
  Future<void> save(ReaderPreferences value) async {
    saveCalls++;
    final gate = saveGate;
    if (gate != null) {
      await gate;
    }
    if (saveError case final error?) {
      throw error;
    }
    preferences = value;
  }
}
