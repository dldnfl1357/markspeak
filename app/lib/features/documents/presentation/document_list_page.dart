import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/presentation/error_messages.dart';
import '../../about/presentation/privacy_and_support_page.dart';
import '../../reader/presentation/reader_page.dart';
import '../domain/document.dart';
import 'document_list_controller.dart';
import 'document_list_item.dart';

final class DocumentListPage extends ConsumerStatefulWidget {
  const DocumentListPage({super.key});

  @override
  ConsumerState<DocumentListPage> createState() => _DocumentListPageState();
}

final class _DocumentListPageState extends ConsumerState<DocumentListPage> {
  bool _actionInProgress = false;

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(documentLibraryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('MarkSpeak'),
        actions: [
          IconButton(
            key: const Key('privacy-and-support'),
            onPressed: _actionInProgress ? null : _openPrivacyAndSupport,
            tooltip: '개인정보 및 지원',
            icon: const Icon(Icons.info_outline_rounded),
          ),
          IconButton(
            onPressed: _actionInProgress
                ? null
                : () => ref.read(documentLibraryProvider.notifier).reload(),
            tooltip: '문서 목록 새로고침',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: library.when(
        loading: () => const _LibraryLoading(),
        error: (error, stackTrace) => _LibraryError(
          message: documentFailureMessage(error),
          onRetry: () => ref.read(documentLibraryProvider.notifier).reload(),
        ),
        data: (items) => items.isEmpty
            ? _EmptyLibrary(
                onImport: _actionInProgress ? null : _importDocument,
              )
            : RefreshIndicator(
                onRefresh: () =>
                    ref.read(documentLibraryProvider.notifier).reload(),
                child: ListView.separated(
                  key: const Key('document-list'),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: items.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _DocumentCard(
                      item: item,
                      enabled: !_actionInProgress,
                      onOpen: () => _openReader(item.document),
                      onDelete: () => _confirmDelete(item.document),
                    );
                  },
                ),
              ),
      ),
      floatingActionButton: library.value?.isNotEmpty == true
          ? FloatingActionButton.extended(
              key: const Key('import-document-fab'),
              onPressed: _actionInProgress ? null : _importDocument,
              tooltip: 'Markdown 파일 가져오기',
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('파일 가져오기'),
            )
          : null,
    );
  }

  Future<void> _openPrivacyAndSupport() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (context) => const PrivacyAndSupportPage()),
    );
  }

  Future<void> _importDocument() async {
    if (_actionInProgress) {
      return;
    }
    setState(() => _actionInProgress = true);
    try {
      final result = await ref
          .read(documentLibraryProvider.notifier)
          .importDocument();
      if (!mounted || result == null) {
        return;
      }
      if (result.alreadyImported) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('이미 가져온 문서예요. 기존 문서를 엽니다.')),
        );
      }
      await _openReader(result.document);
    } catch (error) {
      if (mounted) {
        _showError(documentFailureMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _actionInProgress = false);
      }
    }
  }

  Future<void> _openReader(Document document) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => ReaderPage(documentId: document.id),
      ),
    );
    if (mounted) {
      await ref.read(documentLibraryProvider.notifier).reload();
    }
  }

  Future<void> _confirmDelete(Document document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('문서를 삭제할까요?'),
        content: Text(
          '“${document.displayName}”의 앱 내부 복사본과 재생 위치를 삭제합니다. '
          '기기에 있던 원본 파일은 삭제하지 않아요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _actionInProgress = true);
    try {
      await ref
          .read(documentLibraryProvider.notifier)
          .deleteDocument(document.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('문서를 삭제했어요.')));
      }
    } catch (error) {
      if (mounted) {
        _showError(documentFailureMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _actionInProgress = false);
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: SnackBarAction(label: '확인', onPressed: () {}),
      ),
    );
  }
}

final class _LibraryLoading extends StatelessWidget {
  const _LibraryLoading();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        label: '문서 목록 불러오는 중',
        child: const CircularProgressIndicator(),
      ),
    );
  }
}

final class _LibraryError extends StatelessWidget {
  const _LibraryError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('다시 시도'),
            ),
          ],
        ),
      ),
    );
  }
}

final class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onImport});

  final VoidCallback? onImport;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.auto_stories_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 20),
            Text(
              '들을 문서를 가져와 보세요',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Markdown 파일은 이 기기 안에만 복사되고, 기기의 내장 음성으로 재생됩니다.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('import-document-empty'),
              onPressed: onImport,
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('Markdown 파일 가져오기'),
            ),
          ],
        ),
      ),
    );
  }
}

final class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.item,
    required this.enabled,
    required this.onOpen,
    required this.onDelete,
  });

  final DocumentListItem item;
  final bool enabled;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final document = item.document;
    final progressLabel = _progressLabel(item);
    return Semantics(
      button: true,
      enabled: enabled,
      label: '${document.displayName}, $progressLabel',
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          enabled: enabled,
          onTap: enabled ? onOpen : null,
          contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          leading: const CircleAvatar(child: Icon(Icons.description_outlined)),
          title: Text(
            document.displayName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${_formatDate(document.importedAt)} · '
              '${formatFileSize(document.sizeBytes)}\n$progressLabel',
            ),
          ),
          isThreeLine: true,
          trailing: Semantics(
            button: true,
            enabled: enabled,
            label: '${document.displayName} 삭제',
            onTap: enabled ? onDelete : null,
            child: ExcludeSemantics(
              child: IconButton(
                onPressed: enabled ? onDelete : null,
                tooltip: '${document.displayName} 삭제',
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _progressLabel(DocumentListItem item) {
    final progress = item.progress;
    if (progress == null) {
      return '아직 재생하지 않음';
    }
    if (progress.completed) {
      return '끝까지 재생함';
    }
    return '${progress.segmentIndex + 1}번째 구간부터 이어 듣기';
  }

  static String _formatDate(DateTime value) {
    final local = value.toLocal();
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    return '${local.year}.${twoDigits(local.month)}.${twoDigits(local.day)} '
        '${twoDigits(local.hour)}:${twoDigits(local.minute)} 가져옴';
  }
}
