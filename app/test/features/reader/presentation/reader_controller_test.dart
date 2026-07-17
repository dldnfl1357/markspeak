import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/reader/presentation/reader_controller.dart';
import 'package:markdown_voice/features/settings/domain/reader_preferences.dart';
import 'package:markdown_voice/providers.dart';

import '../../../support/fake_document_repository.dart';
import '../../../support/fake_reader_dependencies.dart';
import '../../../support/fake_speech_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('settings apply is cancelled when the reader is disposed', () async {
    final preferencesStore = MemoryReaderPreferencesStore();
    final engine = FakeSpeechEngine();
    final container = ProviderContainer(
      overrides: [
        documentRepositoryProvider.overrideWith(
          (ref) async =>
              FakeDocumentRepository(documents: [fakeOpenedDocument()]),
        ),
        speechEngineFactoryProvider.overrideWithValue(() => engine),
        readerPreferencesStoreProvider.overrideWithValue(preferencesStore),
      ],
    );
    final provider = readerControllerProvider('document-a');
    final subscription = container.listen(provider, (_, _) {});
    final saveGate = Completer<void>();
    var containerDisposed = false;

    try {
      await container.read(provider.future);
      preferencesStore.saveGate = saveGate.future;

      final applying = container
          .read(provider.notifier)
          .applyPreferences(
            ReaderPreferences.defaults.copyWith(speechRate: 0.6),
          );
      await _settleUntil(() => preferencesStore.saveCalls == 1);

      subscription.close();
      container.dispose();
      containerDisposed = true;
      saveGate.complete();

      await expectLater(applying, completion(isFalse));
      await _settleUntil(() => engine.isDisposed);
    } finally {
      if (!saveGate.isCompleted) {
        saveGate.complete();
      }
      if (!containerDisposed) {
        subscription.close();
        container.dispose();
      }
    }
  });
}

Future<void> _settleUntil(bool Function() condition) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    if (condition()) {
      return;
    }
    await Future<void>.delayed(Duration.zero);
  }
  fail('Condition did not settle');
}
