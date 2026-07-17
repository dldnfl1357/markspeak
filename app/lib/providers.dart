import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/documents/application/import_document.dart';
import 'features/documents/data/file_selector_document_picker.dart';
import 'features/documents/data/local_document_repository.dart';
import 'features/documents/domain/document_failure.dart';
import 'features/documents/domain/document_repository.dart';
import 'features/playback/data/flutter_tts_speech_engine.dart';
import 'features/playback/domain/speech_engine.dart';
import 'features/reader/domain/markdown_speech_compiler.dart';
import 'features/settings/data/shared_preferences_reader_preferences_store.dart';
import 'features/settings/domain/reader_preferences.dart';

typedef SpeechEngineFactory = SpeechEngine Function();
typedef DocumentRepositoryFactory = Future<DocumentRepository> Function();

const _repositoryCleanupAttempts = 2;

final documentRepositoryFactoryProvider = Provider<DocumentRepositoryFactory>(
  (ref) => LocalDocumentRepository.inApplicationSupportDirectory,
);

final documentRepositoryProvider = FutureProvider<DocumentRepository>((
  ref,
) async {
  final createRepository = ref.read(documentRepositoryFactoryProvider);
  DocumentRepository? repository;
  Future<void>? cleanup;
  var disposed = false;

  Future<void> cleanupRepository() {
    final current = repository;
    if (current == null) {
      return Future.value();
    }
    return cleanup ??= _closeRepositoryAfterDisposal(current);
  }

  ref.onDispose(() {
    disposed = true;
    unawaited(cleanupRepository());
  });

  repository = await createRepository();
  if (disposed || !ref.mounted) {
    await cleanupRepository();
    throw const DocumentStorageFailure('repository_provider_disposed');
  }
  return repository;
});

Future<void> _closeRepositoryAfterDisposal(
  DocumentRepository repository,
) async {
  for (var attempt = 0; attempt < _repositoryCleanupAttempts; attempt++) {
    try {
      await repository.close();
      return;
    } catch (_) {
      // Provider teardown has no observer; retry without leaking an async error.
    }
  }
}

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
