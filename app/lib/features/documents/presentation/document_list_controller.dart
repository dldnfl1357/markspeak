import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers.dart';
import '../application/import_document.dart';
import '../domain/document.dart';
import 'document_list_item.dart';

final documentLibraryProvider =
    AsyncNotifierProvider<DocumentListController, List<DocumentListItem>>(
      DocumentListController.new,
    );

final class DocumentListController
    extends AsyncNotifier<List<DocumentListItem>> {
  @override
  Future<List<DocumentListItem>> build() => _loadItems();

  Future<ImportedDocument?> importDocument() async {
    final repository = await ref.read(documentRepositoryProvider.future);
    final result = await ImportDocument(
      picker: ref.read(documentPickerProvider),
      repository: repository,
    )();
    if (result != null) {
      state = AsyncData(await _loadItems());
    }
    return result;
  }

  Future<void> deleteDocument(String documentId) async {
    final repository = await ref.read(documentRepositoryProvider.future);
    await repository.deleteDocument(documentId);
    state = AsyncData(await _loadItems());
  }

  Future<void> reload() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_loadItems);
  }

  Future<List<DocumentListItem>> _loadItems() async {
    final repository = await ref.read(documentRepositoryProvider.future);
    final documents = await repository.listDocuments();
    return Future.wait(
      documents.map((document) async {
        final progress = await repository.loadProgress(document.id);
        return DocumentListItem(document: document, progress: progress);
      }),
    );
  }
}
