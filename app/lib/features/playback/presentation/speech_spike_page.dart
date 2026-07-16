import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/speech_engine.dart';

final class SpeechSpikePage extends StatefulWidget {
  const SpeechSpikePage({required this.speechEngine, super.key});

  final SpeechEngine speechEngine;

  @override
  State<SpeechSpikePage> createState() => _SpeechSpikePageState();
}

final class _SpeechSpikePageState extends State<SpeechSpikePage> {
  static const _koreanText = '안녕하세요. Markdown Voice 음성 재생 테스트입니다.';
  static const _englishText =
      'Hello. This is the Markdown Voice speech playback test.';

  final _eventLog = <String>[];
  StreamSubscription<SpeechEngineEvent>? _eventSubscription;
  String _status = '대기 중';
  int _utteranceSequence = 0;
  bool _commandInProgress = false;

  @override
  void initState() {
    super.initState();
    _eventSubscription = widget.speechEngine.events.listen(_onEngineEvent);
  }

  @override
  void dispose() {
    unawaited(_eventSubscription?.cancel());
    unawaited(widget.speechEngine.dispose());
    super.dispose();
  }

  Future<void> _playKorean() =>
      _speak(locale: 'ko-KR', text: _koreanText, languageLabel: '한국어');

  Future<void> _playEnglish() =>
      _speak(locale: 'en-US', text: _englishText, languageLabel: '영어');

  Future<void> _speak({
    required String locale,
    required String text,
    required String languageLabel,
  }) async {
    if (_commandInProgress) {
      return;
    }
    setState(() {
      _commandInProgress = true;
      _status = '$languageLabel 음성 준비 중';
    });

    final utteranceId = 'spike-${_utteranceSequence++}';
    try {
      await widget.speechEngine.configure(VoiceConfiguration(locale: locale));
      await widget.speechEngine.speak(
        SpeechUtterance(id: utteranceId, text: text),
      );
    } on SpeechEngineException {
      if (mounted) {
        setState(() {
          _status = '음성을 시작하지 못했습니다. 기기 음성 설정을 확인해 주세요.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _commandInProgress = false;
        });
      }
    }
  }

  Future<void> _stop() async {
    if (_commandInProgress) {
      return;
    }
    setState(() {
      _commandInProgress = true;
    });
    try {
      await widget.speechEngine.stop();
      if (mounted) {
        setState(() {
          _status = '정지됨';
        });
      }
    } on SpeechEngineException {
      if (mounted) {
        setState(() {
          _status = '음성을 정지하지 못했습니다. 다시 시도해 주세요.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _commandInProgress = false;
        });
      }
    }
  }

  void _onEngineEvent(SpeechEngineEvent event) {
    final message = switch (event) {
      SpeechStartedEvent() => 'started',
      SpeechProgressEvent(:final start, :final end) => 'progress $start-$end',
      SpeechCompletedEvent() => 'completed',
      SpeechCancelledEvent() => 'cancelled',
      SpeechFailedEvent(:final code) => 'failed $code',
    };
    debugPrint(
      'speech_engine_event=$message utterance_id=${event.utteranceId}',
    );

    if (!mounted) {
      return;
    }
    setState(() {
      _eventLog.insert(0, '${event.utteranceId}: $message');
      if (_eventLog.length > 8) {
        _eventLog.removeLast();
      }
      _status = switch (event.kind) {
        SpeechEngineEventKind.started => '재생 중',
        SpeechEngineEventKind.progress => '재생 중',
        SpeechEngineEventKind.completed => '재생 완료',
        SpeechEngineEventKind.cancelled => '정지됨',
        SpeechEngineEventKind.failed => '재생 오류. 기기 음성 설정을 확인해 주세요.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Markdown Voice')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              '온디바이스 TTS 기술 점검',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            const Text(
              '아래 고정 문장을 기기의 내장 음성으로 재생합니다. '
              '문장과 파일 정보는 네트워크로 전송하지 않습니다.',
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  key: const Key('play-korean'),
                  onPressed: _commandInProgress ? null : _playKorean,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('한국어 재생'),
                ),
                FilledButton.tonalIcon(
                  key: const Key('play-english'),
                  onPressed: _commandInProgress ? null : _playEnglish,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('English 재생'),
                ),
                OutlinedButton.icon(
                  key: const Key('stop-speech'),
                  onPressed: _commandInProgress ? null : _stop,
                  icon: const Icon(Icons.stop),
                  label: const Text('정지'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Semantics(
              liveRegion: true,
              label: 'TTS 상태: $_status',
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('상태: $_status'),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('콜백 순서', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (_eventLog.isEmpty)
              const Text('아직 수신한 콜백이 없습니다.')
            else
              ..._eventLog.map(
                (event) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(event),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
