import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/presentation/error_messages.dart';
import '../../playback/domain/playback_state.dart';
import '../../playback/presentation/player_bar.dart';
import '../../settings/domain/reader_preferences.dart';
import '../../settings/presentation/reader_settings_sheet.dart';
import 'reader_controller.dart';
import 'reader_view_state.dart';

final class ReaderPage extends ConsumerWidget {
  const ReaderPage({required this.documentId, super.key});

  final String documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reader = ref.watch(readerControllerProvider(documentId));
    final value = reader.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(value?.openedDocument.document.displayName ?? '문서 열기'),
        actions: [
          IconButton(
            key: const Key('reader-settings'),
            onPressed: value == null || value.isApplyingSettings
                ? null
                : () => _showSettings(context, ref, value),
            tooltip: '읽기 설정',
            icon: value?.isApplyingSettings == true
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: reader.when(
        loading: () => Center(
          child: Semantics(
            label: '문서와 음성 준비 중',
            child: const CircularProgressIndicator(),
          ),
        ),
        error: (error, stackTrace) => _ReaderError(
          message: readerFailureMessage(error),
          onRetry: () => ref.invalidate(readerControllerProvider(documentId)),
        ),
        data: (state) => _ReaderContent(
          state: state,
          onPlayOrPause: () => unawaited(
            ref
                .read(readerControllerProvider(documentId).notifier)
                .playOrPause(),
          ),
          onStop: () => unawaited(
            ref.read(readerControllerProvider(documentId).notifier).stop(),
          ),
          onPrevious: () => unawaited(
            ref.read(readerControllerProvider(documentId).notifier).previous(),
          ),
          onNext: () => unawaited(
            ref.read(readerControllerProvider(documentId).notifier).next(),
          ),
        ),
      ),
    );
  }

  Future<void> _showSettings(
    BuildContext context,
    WidgetRef ref,
    ReaderViewState state,
  ) async {
    final preferences = await showModalBottomSheet<ReaderPreferences>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.9,
        child: ReaderSettingsSheet(
          initialPreferences: state.preferences,
          voices: state.voices,
        ),
      ),
    );
    if (preferences == null || !context.mounted) {
      return;
    }
    await ref
        .read(readerControllerProvider(documentId).notifier)
        .applyPreferences(preferences);
  }
}

final class _ReaderContent extends StatelessWidget {
  const _ReaderContent({
    required this.state,
    required this.onPlayOrPause,
    required this.onStop,
    required this.onPrevious,
    required this.onNext,
  });

  final ReaderViewState state;
  final VoidCallback onPlayOrPause;
  final VoidCallback onStop;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maximumPlayerHeight = (constraints.maxHeight * 0.58).clamp(
          220.0,
          constraints.maxHeight,
        );
        return Column(
          children: [
            Expanded(
              child: _MarkdownReader(markdown: state.openedDocument.markdown),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maximumPlayerHeight),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ReaderNotices(state: state),
                      PlayerBar(
                        playback: state.playback,
                        currentSegment: state.currentSegment,
                        overallProgress: state.overallProgress,
                        controlsEnabled: !state.isApplyingSettings,
                        onPlayOrPause: onPlayOrPause,
                        onStop: onStop,
                        onPrevious: onPrevious,
                        onNext: onNext,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

final class _MarkdownReader extends StatelessWidget {
  const _MarkdownReader({required this.markdown});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    if (markdown.trim().isEmpty) {
      return const Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.notes_rounded, size: 48),
              SizedBox(height: 16),
              Text('빈 Markdown 문서예요.', textAlign: TextAlign.center),
              SizedBox(height: 4),
              Text(
                '내용을 추가한 파일을 다시 가져오면 음성으로 들을 수 있어요.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final baseStyle = MarkdownStyleSheet.fromTheme(theme);
    return SelectionArea(
      child: Markdown(
        key: const Key('markdown-reader'),
        data: markdown,
        selectable: false,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        styleSheet: baseStyle.copyWith(
          p: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
          blockSpacing: 16,
          h1: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
          h2: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
          h3: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.4,
          ),
        ),
        imageBuilder: (uri, title, alt) {
          final description = alt?.trim();
          final label = description == null || description.isEmpty
              ? '이미지'
              : '이미지: $description';
          return Semantics(
            image: true,
            label: label,
            child: ExcludeSemantics(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.image_outlined),
                    const SizedBox(width: 8),
                    Flexible(child: Text(label)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

final class _ReaderNotices extends StatelessWidget {
  const _ReaderNotices({required this.state});

  final ReaderViewState state;

  @override
  Widget build(BuildContext context) {
    final notices = <({IconData icon, String message})>[];
    if (state.voicesLoadFailed) {
      notices.add((
        icon: Icons.record_voice_over_outlined,
        message: '설치된 음성 목록을 불러오지 못했어요. 시스템 기본 음성으로 재생합니다.',
      ));
    }
    if (state.playback.voiceFallbackApplied) {
      notices.add((
        icon: Icons.info_outline_rounded,
        message: '선택했던 음성을 사용할 수 없어 같은 언어의 시스템 기본 음성을 사용합니다.',
      ));
    }
    final playbackError = state.playback.status == PlaybackStatus.error
        ? state.playback.errorCode
        : null;
    final errorCode = playbackError ?? state.settingsErrorCode;
    if (errorCode != null) {
      notices.add((
        icon: Icons.error_outline_rounded,
        message: speechFailureMessage(errorCode),
      ));
    }
    if (notices.isEmpty) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          children: [
            for (final notice in notices)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(notice.icon, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(notice.message)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

final class _ReaderError extends StatelessWidget {
  const _ReaderError({required this.message, required this.onRetry});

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
            Text(message, textAlign: TextAlign.center),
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
