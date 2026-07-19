import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:markdown_voice/features/documents/application/import_document.dart';
import 'package:markdown_voice/features/documents/data/document_database.dart';
import 'package:markdown_voice/features/documents/data/document_file_store.dart';
import 'package:markdown_voice/features/documents/data/file_selector_document_picker.dart';
import 'package:markdown_voice/features/documents/data/local_document_repository.dart';
import 'package:markdown_voice/features/reader/domain/markdown_speech_compiler.dart';
import 'package:markdown_voice/features/reader/domain/speech_segment.dart';
import 'package:path/path.dart' as p;

const _encodedMarkdown = String.fromEnvironment(
  'MARKSPEAK_EXTERNAL_MARKDOWN_BASE64',
);
const _persistImportedDocument = bool.fromEnvironment(
  'MARKSPEAK_PERSIST_IMPORTED_DOCUMENT',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'imports and compiles an externally supplied Markdown document',
    (_) async {
      final sourceRoot = await Directory.systemTemp.createTemp(
        'markspeak-external-source-',
      );
      final applicationRoot = await Directory.systemTemp.createTemp(
        'markspeak-external-app-',
      );
      final sourceFile = File(p.join(sourceRoot.path, 'README.md'));
      await sourceFile.writeAsBytes(
        base64Decode(_encodedMarkdown),
        flush: true,
      );

      final database = await DocumentDatabase.open(
        path: p.join(applicationRoot.path, 'markspeak.sqlite3'),
      );
      final repository = await LocalDocumentRepository.open(
        metadataStore: database,
        fileStore: IoDocumentFileStore(rootDirectory: applicationRoot),
      );
      addTearDown(() async {
        try {
          await repository.close();
        } finally {
          await applicationRoot.delete(recursive: true);
          await sourceRoot.delete(recursive: true);
        }
      });

      final picker = FileSelectorDocumentPicker(
        selectFile: () async => XFile(sourceFile.path),
      );
      final imported = await ImportDocument(
        picker: picker,
        repository: repository,
      )();

      expect(imported, isNotNull);
      expect(imported!.alreadyImported, isFalse);
      expect(imported.document.displayName, 'README.md');
      expect(imported.document.sizeBytes, await sourceFile.length());

      final opened = await repository.openDocument(imported.document.id);
      expect(opened.markdown, contains('# MarkSpeak 개발 가이드'));
      final segments = await const AstMarkdownSpeechCompiler().compile(
        opened.markdown,
        const SpeechCompilationOptions(),
      );
      expect(segments, isNotEmpty);
      expect(segments.first.kind, SpeechSegmentKind.heading);
      expect(segments.first.text, 'MarkSpeak 개발 가이드');

      await repository.deleteDocument(imported.document.id);
      expect(await repository.listDocuments(), isEmpty);
      expect(await sourceFile.exists(), isTrue);
      expect(await sourceFile.readAsBytes(), base64Decode(_encodedMarkdown));
    },
    skip: _encodedMarkdown.isEmpty,
  );

  testWidgets(
    'leaves the supplied Markdown in the production app repository',
    (_) async {
      final sourceRoot = await Directory.systemTemp.createTemp(
        'markspeak-persistent-source-',
      );
      final sourceFile = File(p.join(sourceRoot.path, 'README.md'));
      await sourceFile.writeAsBytes(
        base64Decode(_encodedMarkdown),
        flush: true,
      );
      final repository =
          await LocalDocumentRepository.inApplicationSupportDirectory();
      addTearDown(() async {
        await repository.close();
        await sourceRoot.delete(recursive: true);
      });

      final imported = await ImportDocument(
        picker: FileSelectorDocumentPicker(
          selectFile: () async => XFile(sourceFile.path),
        ),
        repository: repository,
      )();

      expect(imported, isNotNull);
      expect(imported!.document.displayName, 'README.md');
      final opened = await repository.openDocument(imported.document.id);
      expect(opened.markdown, contains('# MarkSpeak 개발 가이드'));
      expect(await sourceFile.exists(), isTrue);
    },
    skip: _encodedMarkdown.isEmpty || !_persistImportedDocument,
  );
}
