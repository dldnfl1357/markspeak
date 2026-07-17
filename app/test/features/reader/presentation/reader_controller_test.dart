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

  test('initialization does not open a document after disposal', () async {
    final repositoryGate = Completer<FakeDocumentRepository>();
    final repository = FakeDocumentRepository(
      documents: [fakeOpenedDocument()],
    );
    final container = ProviderContainer(
      overrides: [
        documentRepositoryProvider.overrideWith((ref) => repositoryGate.future),
        speechEngineFactoryProvider.overrideWithValue(FakeSpeechEngine.new),
        readerPreferencesStoreProvider.overrideWithValue(
          MemoryReaderPreferencesStore(),
        ),
      ],
    );
    final provider = readerControllerProvider('document-a');
    final subscription = container.listen(provider, (_, _) {});
    var containerDisposed = false;

    try {
      final initializing = container.read(provider.future);
      final expectation = expectLater(initializing, throwsA(_readerDisposed));

      subscription.close();
      container.dispose();
      containerDisposed = true;
      repositoryGate.complete(repository);

      await expectation;
      expect(repository.openCalls, 0);
    } finally {
      if (!repositoryGate.isCompleted) {
        repositoryGate.complete(repository);
      }
      if (!containerDisposed) {
        subscription.close();
        container.dispose();
      }
    }
  });

  test('initialization is cancelled after a delayed document open', () async {
    final openGate = Completer<void>();
    final repository = FakeDocumentRepository(documents: [fakeOpenedDocument()])
      ..openGate = openGate.future;
    final preferencesStore = MemoryReaderPreferencesStore();
    final container = _createContainer(repository, preferencesStore);
    final provider = readerControllerProvider('document-a');
    final subscription = container.listen(provider, (_, _) {});
    var containerDisposed = false;

    try {
      final initializing = container.read(provider.future);
      await _settleUntil(() => repository.openCalls == 1);
      final expectation = expectLater(initializing, throwsA(_readerDisposed));

      subscription.close();
      container.dispose();
      containerDisposed = true;
      openGate.complete();

      await expectation;
      expect(preferencesStore.loadCalls, 0);
    } finally {
      if (!openGate.isCompleted) {
        openGate.complete();
      }
      if (!containerDisposed) {
        subscription.close();
        container.dispose();
      }
    }
  });

  test(
    'initialization is cancelled after delayed preference loading',
    () async {
      final loadGate = Completer<void>();
      final repository = FakeDocumentRepository(
        documents: [fakeOpenedDocument()],
      );
      final preferencesStore = MemoryReaderPreferencesStore()
        ..loadGate = loadGate.future;
      final container = _createContainer(repository, preferencesStore);
      final provider = readerControllerProvider('document-a');
      final subscription = container.listen(provider, (_, _) {});
      var containerDisposed = false;

      try {
        final initializing = container.read(provider.future);
        await _settleUntil(() => preferencesStore.loadCalls == 1);
        final expectation = expectLater(initializing, throwsA(_readerDisposed));

        subscription.close();
        container.dispose();
        containerDisposed = true;
        loadGate.complete();

        await expectation;
      } finally {
        if (!loadGate.isCompleted) {
          loadGate.complete();
        }
        if (!containerDisposed) {
          subscription.close();
          container.dispose();
        }
      }
    },
  );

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

final _readerDisposed = isA<StateError>().having(
  (error) => error.message,
  'message',
  'reader_disposed',
);

ProviderContainer _createContainer(
  FakeDocumentRepository repository,
  MemoryReaderPreferencesStore preferencesStore,
) {
  return ProviderContainer(
    overrides: [
      documentRepositoryProvider.overrideWith((ref) async => repository),
      speechEngineFactoryProvider.overrideWithValue(FakeSpeechEngine.new),
      readerPreferencesStoreProvider.overrideWithValue(preferencesStore),
    ],
  );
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
