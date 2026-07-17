import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';
import 'package:path/path.dart' as p;

const _expectedNames = {
  '01-empty-library',
  '02-document-library',
  '03-markdown-reader',
  '04-reading-settings',
  '05-privacy-and-support',
};

Future<void> main() async {
  final outputPath = Platform.environment['MARKSPEAK_SCREENSHOT_OUTPUT_DIR'];
  if (outputPath == null || outputPath.trim().isEmpty) {
    throw StateError('MARKSPEAK_SCREENSHOT_OUTPUT_DIR must be set.');
  }

  final outputDirectory = Directory(outputPath).absolute;
  outputDirectory.createSync(recursive: true);
  final writtenNames = <String>{};

  await integrationDriver(
    onScreenshot: (name, bytes, [_]) async {
      if (!_expectedNames.contains(name) || bytes.isEmpty) {
        return false;
      }
      final outputFile = File(p.join(outputDirectory.path, '$name.png'));
      outputFile.writeAsBytesSync(bytes, flush: true);
      writtenNames.add(name);
      return _isPng(outputFile);
    },
    writeResponseOnFailure: true,
  );

  final missing = _expectedNames.difference(writtenNames);
  if (missing.isNotEmpty) {
    throw StateError('Missing store screenshots: ${missing.join(', ')}');
  }
}

bool _isPng(File file) {
  if (!file.existsSync() || file.lengthSync() < 33) {
    return false;
  }
  const expectedSignature = [137, 80, 78, 71, 13, 10, 26, 10];
  final handle = file.openSync()..setPositionSync(0);
  try {
    final signature = handle.readSync(expectedSignature.length);
    return signature.length == expectedSignature.length &&
        signature.indexed.every(
          (entry) => entry.$2 == expectedSignature[entry.$1],
        );
  } finally {
    handle.closeSync();
  }
}
