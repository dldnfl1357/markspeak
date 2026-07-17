import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers.dart';
import '../application/import_document.dart';
import '../domain/document.dart';
import '../domain/document_repository.dart';
import 'document_list_item.dart';

final documentLibraryProvider =
    AsyncNotifierProvider<DocumentListController, List<DocumentListItem>>(
      DocumentListController.new,
    );

typedef _DocumentListLoad = ({
  int generation,
  Future<List<DocumentListItem>> future,
});

final class DocumentListController
    extends AsyncNotifier<List<DocumentListItem>> {
  Future<ImportedDocument?>? _activeImport;
  _DocumentListLoad? _latestLoad;
  int _loadGeneration = 0;

  @override
  Future<List<DocumentListItem>> build() {
    final repositoryFuture = ref.read(documentRepositoryProvider.future);
    final load = _startLoad(() async {
      final repository = await repositoryFuture;
      return _loadItems(repository);
    });
    return _resolveLatest(load);
  }

  Future<ImportedDocument?> importDocument() {
    final activeImport = _activeImport;
    if (activeImport != null) {
      return activeImport;
    }

    late final Future<ImportedDocument?> operation;
    operation = _runImport().whenComplete(() {
      if (identical(_activeImport, operation)) {
        _activeImport = null;
      }
    });
    _activeImport = operation;
    return operation;
  }

  Future<ImportedDocument?> _runImport() async {
    final repositoryFuture = ref.read(documentRepositoryProvider.future);
    final picker = ref.read(documentPickerProvider);
    final repository = await repositoryFuture;
    if (!ref.mounted) {
      return null;
    }

    final result = await ImportDocument(
      picker: picker,
      repository: repository,
    )();
    if (result != null && ref.mounted) {
      await _refreshItems(repository);
    }
    return result;
  }

  Future<void> deleteDocument(String documentId) async {
    final repositoryFuture = ref.read(documentRepositoryProvider.future);
    final repository = await repositoryFuture;
    await repository.deleteDocument(documentId);
    if (ref.mounted) {
      await _refreshItems(repository);
    }
  }

  Future<void> reload() async {
    if (!ref.mounted) {
      return;
    }

    final repositoryFuture = ref.read(documentRepositoryProvider.future);
    final load = _startLoad(() async {
      final repository = await repositoryFuture;
      return _loadItems(repository);
    });
    state = const AsyncLoading();
    try {
      final items = await load.future;
      if (_canPublish(load)) {
        state = AsyncData(items);
      }
    } catch (error, stackTrace) {
      if (_canPublish(load)) {
        state = AsyncError(error, stackTrace);
      }
    }
  }

  Future<void> _refreshItems(DocumentRepository repository) async {
    final load = _startLoad(() => _loadItems(repository));
    try {
      final items = await load.future;
      if (_canPublish(load)) {
        state = AsyncData(items);
      }
    } catch (error, stackTrace) {
      if (_canPublish(load)) {
        state = AsyncError(error, stackTrace);
      }
      rethrow;
    }
  }

  _DocumentListLoad _startLoad(
    Future<List<DocumentListItem>> Function() loader,
  ) {
    final load = (generation: ++_loadGeneration, future: loader());
    _latestLoad = load;
    return load;
  }

  Future<List<DocumentListItem>> _resolveLatest(
    _DocumentListLoad requestedLoad,
  ) async {
    // Riverpod still publishes build() when its Future completes. Follow any
    // newer load so a slow initial build cannot restore an older snapshot.
    var currentLoad = requestedLoad;
    while (true) {
      try {
        final items = await currentLoad.future;
        final latestLoad = _latestLoad;
        if (latestLoad == null ||
            latestLoad.generation == currentLoad.generation) {
          return items;
        }
        currentLoad = latestLoad;
      } catch (error, stackTrace) {
        final latestLoad = _latestLoad;
        if (latestLoad == null ||
            latestLoad.generation == currentLoad.generation) {
          Error.throwWithStackTrace(error, stackTrace);
        }
        currentLoad = latestLoad;
      }
    }
  }

  bool _canPublish(_DocumentListLoad load) {
    return ref.mounted && load.generation == _loadGeneration;
  }

  Future<List<DocumentListItem>> _loadItems(
    DocumentRepository repository,
  ) async {
    final documents = await repository.listDocuments();
    return Future.wait(
      documents.map((document) async {
        final progress = await repository.loadProgress(document.id);
        return DocumentListItem(document: document, progress: progress);
      }),
    );
  }
}
