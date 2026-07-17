import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/documents/domain/document_failure.dart';
import 'package:markdown_voice/features/documents/domain/document_repository.dart';
import 'package:markdown_voice/providers.dart';

void main() {
  test('repository created after provider disposal is closed', () async {
    final creation = Completer<DocumentRepository>();
    final repository = _CloseControlledRepository();
    final container = ProviderContainer(
      overrides: [
        documentRepositoryFactoryProvider.overrideWithValue(
          () => creation.future,
        ),
      ],
    );
    final providerCompletion = container
        .read(documentRepositoryProvider.future)
        .then<Object?>(
          (value) => value,
          onError: (Object error, StackTrace stackTrace) => error,
        );

    container.dispose();
    creation.complete(repository);
    final providerOutcome = await providerCompletion;
    await _flushMicrotasks();

    expect(repository.closeCalls, 1);
    expect(
      providerOutcome,
      isA<DocumentStorageFailure>().having(
        (failure) => failure.code,
        'code',
        'repository_provider_disposed',
      ),
    );
  });

  test('provider disposal retries a failed repository close', () async {
    final repository = _CloseControlledRepository(closeFailuresRemaining: 2);
    final container = ProviderContainer(
      overrides: [
        documentRepositoryFactoryProvider.overrideWithValue(
          () async => repository,
        ),
      ],
    );
    await container.read(documentRepositoryProvider.future);

    container.dispose();
    await _flushMicrotasks();

    expect(repository.closeCalls, 2);
  });
}

Future<void> _flushMicrotasks() async {
  for (var attempt = 0; attempt < 20; attempt++) {
    await Future<void>.delayed(Duration.zero);
  }
}

final class _CloseControlledRepository implements DocumentRepository {
  _CloseControlledRepository({this.closeFailuresRemaining = 0});

  int closeFailuresRemaining;
  int closeCalls = 0;

  @override
  Future<void> close() async {
    closeCalls++;
    if (closeFailuresRemaining > 0) {
      closeFailuresRemaining--;
      throw const DocumentStorageFailure('metadata_close_failed');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
