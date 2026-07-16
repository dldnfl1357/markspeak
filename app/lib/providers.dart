import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/documents/application/import_document.dart';
import 'features/documents/data/file_selector_document_picker.dart';
import 'features/documents/data/local_document_repository.dart';
import 'features/documents/domain/document_repository.dart';
import 'features/playback/data/flutter_tts_speech_engine.dart';
import 'features/playback/domain/speech_engine.dart';
import 'features/reader/domain/markdown_speech_compiler.dart';
import 'features/settings/data/shared_preferences_reader_preferences_store.dart';
import 'features/settings/domain/reader_preferences.dart';

typedef SpeechEngineFactory = SpeechEngine Function();

final documentRepositoryProvider = FutureProvider<DocumentRepository>((
  ref,
) async {
  final repository =
      await LocalDocumentRepository.inApplicationSupportDirectory();
  ref.onDispose(() => unawaited(repository.close()));
  return repository;
});

final documentPickerProvider = Provider<DocumentPicker>(
  (ref) => FileSelectorDocumentPicker(),
);

final markdownSpeechCompilerProvider = Provider<MarkdownSpeechCompiler>(
  (ref) => const AstMarkdownSpeechCompiler(),
);

final readerPreferencesStoreProvider = Provider<ReaderPreferencesStore>(
  (ref) => SharedPreferencesReaderPreferencesStore(),
);

final speechEngineFactoryProvider = Provider<SpeechEngineFactory>(
  (ref) => FlutterTtsSpeechEngine.new,
);
