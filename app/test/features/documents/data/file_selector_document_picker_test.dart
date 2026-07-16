import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/documents/data/file_selector_document_picker.dart';
import 'package:markdown_voice/features/documents/domain/document_failure.dart';

void main() {
  test('declares Markdown filters for Android and iOS selectors', () {
    final group = FileSelectorDocumentPicker.acceptedTypeGroups.single;

    expect(group.extensions, ['md', 'markdown']);
    expect(group.mimeTypes, ['text/markdown', 'text/plain']);
    expect(
      group.uniformTypeIdentifiers,
      containsAll(['net.daringfireball.markdown', 'public.plain-text']),
    );
  });

  test('returns null when the system selector is cancelled', () async {
    final picker = FileSelectorDocumentPicker(selectFile: () async => null);

    expect(await picker.pickMarkdownDocument(), isNull);
  });

  test('wraps a selected file as a repeatable byte stream', () async {
    final directory = await Directory.systemTemp.createTemp(
      'markspeak-selector-',
    );
    addTearDown(() async {
      await directory.delete(recursive: true);
    });
    final file = File('${directory.path}/picked.md');
    await file.writeAsString('picked');
    final picker = FileSelectorDocumentPicker(
      selectFile: () async => XFile(file.path),
    );

    final source = await picker.pickMarkdownDocument();

    expect(source?.displayName, 'picked.md');
    expect(source?.declaredSizeBytes, 6);
    expect(await source!.openRead().expand((chunk) => chunk).length, 6);
    expect(await source.openRead().expand((chunk) => chunk).length, 6);
  });

  test('maps selector read failures to a stable failure', () async {
    final picker = FileSelectorDocumentPicker(
      selectFile: () async => throw StateError('simulated failure'),
    );

    await expectLater(
      picker.pickMarkdownDocument(),
      throwsA(isA<DocumentPickerFailure>()),
    );
  });
}
