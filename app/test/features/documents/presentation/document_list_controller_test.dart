import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/documents/presentation/document_list_controller.dart';
import 'package:markdown_voice/providers.dart';

import '../../../support/fake_document_repository.dart';
import '../../../support/fake_reader_dependencies.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('concurrent import requests share one picker operation', () async {
    final repository = FakeDocumentRepository();
    final pickGate = Completer<void>();
    final picker = QueueDocumentPicker([
      MemoryDocumentImportSource(
        displayName: 'shared.md',
        markdown: '# Shared request',
      ),
    ])..pickGate = pickGate.future;
    final container = _createContainer(repository, picker);
    final subscription = container.listen(documentLibraryProvider, (_, _) {});

    try {
      await container.read(documentLibraryProvider.future);
      final controller = container.read(documentLibraryProvider.notifier);

      final first = controller.importDocument();
      final second = controller.importDocument();
      await _flushMicrotasks();

      expect(picker.calls, 1);
      pickGate.complete();

      final results = await Future.wait([first, second]);
      expect(results, everyElement(isNotNull));
      expect(results[0]!.document.id, results[1]!.document.id);
      expect(
        container.read(documentLibraryProvider).requireValue,
        hasLength(1),
      );
    } finally {
      if (!pickGate.isCompleted) {
        pickGate.complete();
      }
      subscription.close();
      container.dispose();
    }
  });

  test('import completion does not update a disposed controller', () async {
    final repository = FakeDocumentRepository();
    final pickGate = Completer<void>();
    final picker = QueueDocumentPicker([
      MemoryDocumentImportSource(
        displayName: 'detached.md',
        markdown: '# Detached request',
      ),
    ])..pickGate = pickGate.future;
    final container = _createContainer(repository, picker);
    final subscription = container.listen(documentLibraryProvider, (_, _) {});
    var containerDisposed = false;

    try {
      await container.read(documentLibraryProvider.future);
      final importing = container
          .read(documentLibraryProvider.notifier)
          .importDocument();
      await _settleUntil(() => picker.calls == 1);

      subscription.close();
      container.dispose();
      containerDisposed = true;
      pickGate.complete();

      await expectLater(importing, completion(isNotNull));
      expect(await repository.listDocuments(), hasLength(1));
    } finally {
      if (!pickGate.isCompleted) {
        pickGate.complete();
      }
      if (!containerDisposed) {
        subscription.close();
        container.dispose();
      }
    }
  });

  test('an older reload cannot overwrite a newer document list', () async {
    final repository = FakeDocumentRepository();
    final container = _createContainer(repository, QueueDocumentPicker());
    final subscription = container.listen(documentLibraryProvider, (_, _) {});
    final olderGate = Completer<void>();
    final newerGate = Completer<void>();

    try {
      await container.read(documentLibraryProvider.future);
      final controller = container.read(documentLibraryProvider.notifier);

      repository.listGate = olderGate.future;
      final olderReload = controller.reload();
      await _settleUntil(() => repository.listCalls == 2);

      await repository.importSource(
        MemoryDocumentImportSource(
          displayName: 'latest.md',
          markdown: '# Latest list',
        ),
      );
      repository.listGate = newerGate.future;
      final newerReload = controller.reload();
      await _settleUntil(() => repository.listCalls == 3);

      newerGate.complete();
      await newerReload;
      expect(
        container
            .read(documentLibraryProvider)
            .requireValue
            .single
            .document
            .displayName,
        'latest.md',
      );

      olderGate.complete();
      await olderReload;
      expect(
        container
            .read(documentLibraryProvider)
            .requireValue
            .single
            .document
            .displayName,
        'latest.md',
      );
    } finally {
      if (!olderGate.isCompleted) {
        olderGate.complete();
      }
      if (!newerGate.isCompleted) {
        newerGate.complete();
      }
      subscription.close();
      container.dispose();
    }
  });

  test('initial loading cannot overwrite a newer explicit reload', () async {
    final repository = FakeDocumentRepository();
    final initialGate = Completer<void>();
    final reloadGate = Completer<void>();
    repository.listGate = initialGate.future;
    final container = _createContainer(repository, QueueDocumentPicker());
    final subscription = container.listen(documentLibraryProvider, (_, _) {});

    try {
      await _settleUntil(() => repository.listCalls == 1);
      await repository.importSource(
        MemoryDocumentImportSource(
          displayName: 'reloaded.md',
          markdown: '# Reloaded list',
        ),
      );

      repository.listGate = reloadGate.future;
      final reloading = container
          .read(documentLibraryProvider.notifier)
          .reload();
      await _settleUntil(() => repository.listCalls == 2);
      reloadGate.complete();
      await reloading;
      expect(
        container
            .read(documentLibraryProvider)
            .requireValue
            .single
            .document
            .displayName,
        'reloaded.md',
      );

      initialGate.complete();
      await _flushMicrotasks();
      expect(
        container
            .read(documentLibraryProvider)
            .requireValue
            .single
            .document
            .displayName,
        'reloaded.md',
      );
    } finally {
      if (!initialGate.isCompleted) {
        initialGate.complete();
      }
      if (!reloadGate.isCompleted) {
        reloadGate.complete();
      }
      subscription.close();
      container.dispose();
    }
  });

  test('a failed latest import refresh publishes an error state', () async {
    final repository = FakeDocumentRepository();
    final picker = QueueDocumentPicker([
      MemoryDocumentImportSource(
        displayName: 'imported.md',
        markdown: '# Imported before refresh failure',
      ),
    ]);
    final container = _createContainer(repository, picker);
    final subscription = container.listen(documentLibraryProvider, (_, _) {});

    try {
      await container.read(documentLibraryProvider.future);
      repository.listError = StateError('list failed');

      final importing = container
          .read(documentLibraryProvider.notifier)
          .importDocument();

      await expectLater(importing, throwsStateError);
      expect(container.read(documentLibraryProvider).hasError, isTrue);
      repository.listError = null;
      expect(await repository.listDocuments(), hasLength(1));
    } finally {
      subscription.close();
      container.dispose();
    }
  });
}

ProviderContainer _createContainer(
  FakeDocumentRepository repository,
  QueueDocumentPicker picker,
) {
  return ProviderContainer(
    overrides: [
      documentRepositoryProvider.overrideWith((ref) async => repository),
      documentPickerProvider.overrideWithValue(picker),
    ],
  );
}

Future<void> _flushMicrotasks() async {
  for (var attempt = 0; attempt < 10; attempt++) {
    await Future<void>.delayed(Duration.zero);
  }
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
