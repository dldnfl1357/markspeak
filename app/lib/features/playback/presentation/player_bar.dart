import 'package:flutter/material.dart';

import '../../reader/domain/speech_segment.dart';
import '../domain/playback_state.dart';

final class PlayerBar extends StatelessWidget {
  const PlayerBar({
    required this.playback,
    required this.currentSegment,
    required this.overallProgress,
    required this.controlsEnabled,
    required this.onPlayOrPause,
    required this.onStop,
    required this.onPrevious,
    required this.onNext,
    super.key,
  });

  final PlaybackState playback;
  final SpeechSegment? currentSegment;
  final double overallProgress;
  final bool controlsEnabled;
  final VoidCallback onPlayOrPause;
  final VoidCallback onStop;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final segmentCount = playback.segmentCount;
    final hasSegments = segmentCount > 0;
    final currentNumber = hasSegments ? playback.segmentIndex + 1 : 0;
    final primaryEnabled =
        controlsEnabled &&
        playback.isPrepared &&
        hasSegments &&
        playback.status != PlaybackStatus.loading &&
        playback.status != PlaybackStatus.idle;

    return Material(
      color: colorScheme.surfaceContainer,
      elevation: 8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    hasSegments
                        ? '구간 $currentNumber / $segmentCount'
                        : '읽을 구간 없음',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                Text('${(overallProgress * 100).round()}%'),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: overallProgress,
              semanticsLabel: '문서 재생 진행률',
            ),
            const SizedBox(height: 12),
            if (currentSegment case final segment?)
              Semantics(
                label: '현재 읽을 구간: ${segment.text}',
                liveRegion: playback.status == PlaybackStatus.playing,
                child: ExcludeSemantics(
                  child: Text(
                    segment.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              )
            else
              Text(
                '이 문서에는 음성으로 읽을 내용이 없어요.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                _PlayerIconButton(
                  widgetKey: const Key('playback-previous'),
                  label: '이전 구간',
                  onPressed:
                      controlsEnabled &&
                          playback.isPrepared &&
                          hasSegments &&
                          playback.segmentIndex > 0
                      ? onPrevious
                      : null,
                  icon: const Icon(Icons.skip_previous_rounded),
                ),
                FilledButton.icon(
                  key: const Key('playback-primary'),
                  onPressed: primaryEnabled ? onPlayOrPause : null,
                  icon: Icon(_primaryIcon(playback.status)),
                  label: Text(_primaryLabel(playback)),
                ),
                _PlayerIconButton(
                  widgetKey: const Key('playback-next'),
                  label: '다음 구간',
                  onPressed:
                      controlsEnabled &&
                          playback.isPrepared &&
                          hasSegments &&
                          playback.segmentIndex < segmentCount - 1
                      ? onNext
                      : null,
                  icon: const Icon(Icons.skip_next_rounded),
                ),
                _PlayerIconButton(
                  widgetKey: const Key('playback-stop'),
                  label: '재생 정지',
                  onPressed:
                      controlsEnabled &&
                          playback.isPrepared &&
                          (playback.status == PlaybackStatus.playing ||
                              playback.status == PlaybackStatus.paused)
                      ? onStop
                      : null,
                  icon: const Icon(Icons.stop_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _primaryLabel(PlaybackState playback) {
    if (playback.status == PlaybackStatus.error && !playback.isPrepared) {
      return '재생 준비 필요';
    }
    return switch (playback.status) {
      PlaybackStatus.playing => '일시정지',
      PlaybackStatus.paused => '계속 재생',
      PlaybackStatus.completed => '처음부터 재생',
      PlaybackStatus.loading => '준비 중',
      PlaybackStatus.error => '다시 재생',
      _ => '재생',
    };
  }

  static IconData _primaryIcon(PlaybackStatus status) {
    return status == PlaybackStatus.playing
        ? Icons.pause_rounded
        : Icons.play_arrow_rounded;
  }
}

final class _PlayerIconButton extends StatelessWidget {
  const _PlayerIconButton({
    required this.widgetKey,
    required this.label,
    required this.onPressed,
    required this.icon,
  });

  final Key widgetKey;
  final String label;
  final VoidCallback? onPressed;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: IconButton.outlined(
          key: widgetKey,
          onPressed: onPressed,
          tooltip: label,
          icon: icon,
        ),
      ),
    );
  }
}
