import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:markdown_voice/app/app.dart';
import 'package:markdown_voice/features/documents/application/import_document.dart';
import 'package:markdown_voice/features/documents/domain/document_repository.dart';
import 'package:markdown_voice/features/playback/domain/speech_engine.dart';
import 'package:markdown_voice/features/reader/presentation/reader_page.dart';
import 'package:markdown_voice/features/settings/domain/reader_preferences.dart';
import 'package:markdown_voice/providers.dart';

Widget markspeakTestApp({
  required DocumentRepository repository,
  required DocumentPicker picker,
  required SpeechEngine engine,
  required ReaderPreferencesStore preferencesStore,
}) {
  return ProviderScope(
    overrides: [
      documentRepositoryProvider.overrideWith((ref) async => repository),
      documentPickerProvider.overrideWithValue(picker),
      speechEngineFactoryProvider.overrideWithValue(() => engine),
      readerPreferencesStoreProvider.overrideWithValue(preferencesStore),
    ],
    child: const MarkdownVoiceApp(),
  );
}

Widget readerTestApp({
  required String documentId,
  required DocumentRepository repository,
  required SpeechEngine engine,
  required ReaderPreferencesStore preferencesStore,
  double textScale = 1,
}) {
  return ProviderScope(
    overrides: [
      documentRepositoryProvider.overrideWith((ref) async => repository),
      speechEngineFactoryProvider.overrideWithValue(() => engine),
      readerPreferencesStoreProvider.overrideWithValue(preferencesStore),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4056A1)),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4056A1),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: ReaderPage(documentId: documentId),
    ),
  );
}
