import 'package:flutter/material.dart';

import '../../playback/domain/speech_engine.dart';
import '../../reader/domain/speech_segment.dart';
import '../domain/reader_preferences.dart';

final class ReaderSettingsSheet extends StatefulWidget {
  const ReaderSettingsSheet({
    required this.initialPreferences,
    required this.voices,
    super.key,
  });

  final ReaderPreferences initialPreferences;
  final List<InstalledVoice> voices;

  @override
  State<ReaderSettingsSheet> createState() => _ReaderSettingsSheetState();
}

final class _ReaderSettingsSheetState extends State<ReaderSettingsSheet> {
  late String _locale;
  late String _voiceId;
  late double _speechRate;
  late double _pitch;
  late CodeBlockPolicy _codeBlockPolicy;

  @override
  void initState() {
    super.initState();
    final preferences = widget.initialPreferences;
    _locale = preferences.locale;
    _voiceId = preferences.voiceId ?? '';
    _speechRate = preferences.speechRate;
    _pitch = preferences.pitch;
    _codeBlockPolicy = preferences.codeBlockPolicy;
  }

  @override
  Widget build(BuildContext context) {
    final locales = <String>{
      _locale,
      ...widget.voices.map((voice) => voice.locale),
    }.toList()..sort();
    final localeVoices = widget.voices
        .where((voice) => voice.locale == _locale)
        .toList(growable: false);
    if (_voiceId.isNotEmpty &&
        !localeVoices.any(
          (voice) => voice.id == _voiceId && !voice.networkRequired,
        )) {
      _voiceId = '';
    }

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '읽기 설정',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: '설정 닫기',
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              children: [
                DropdownButtonFormField<String>(
                  key: const Key('settings-locale'),
                  initialValue: _locale,
                  decoration: const InputDecoration(
                    labelText: '언어와 지역',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final locale in locales)
                      DropdownMenuItem(value: locale, child: Text(locale)),
                  ],
                  onChanged: (locale) {
                    if (locale == null) {
                      return;
                    }
                    setState(() {
                      _locale = locale;
                      _voiceId = '';
                    });
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('settings-voice-$_locale'),
                  initialValue: _voiceId,
                  decoration: const InputDecoration(
                    labelText: '음성',
                    helperText: '오프라인 사용을 위해 다운로드된 음성을 선택하세요.',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('시스템 기본 음성')),
                    for (final voice in localeVoices)
                      DropdownMenuItem(
                        value: voice.id,
                        enabled: !voice.networkRequired,
                        child: Text(
                          voice.networkRequired
                              ? '${voice.name} · 온라인 필요'
                              : voice.name,
                        ),
                      ),
                  ],
                  onChanged: (voiceId) {
                    if (voiceId != null) {
                      setState(() => _voiceId = voiceId);
                    }
                  },
                ),
                const SizedBox(height: 24),
                _SliderSetting(
                  label: '읽기 속도',
                  valueLabel: '${(_speechRate * 2).toStringAsFixed(1)}배',
                  value: _speechRate,
                  minimum: 0.1,
                  maximum: 1,
                  divisions: 18,
                  onChanged: (value) => setState(() => _speechRate = value),
                ),
                const SizedBox(height: 16),
                _SliderSetting(
                  label: '음높이',
                  valueLabel: _pitch.toStringAsFixed(1),
                  value: _pitch,
                  minimum: 0.5,
                  maximum: 2,
                  divisions: 15,
                  onChanged: (value) => setState(() => _pitch = value),
                ),
                const SizedBox(height: 24),
                Text('코드 블록', style: Theme.of(context).textTheme.titleMedium),
                RadioGroup<CodeBlockPolicy>(
                  groupValue: _codeBlockPolicy,
                  onChanged: (policy) {
                    if (policy != null) {
                      setState(() => _codeBlockPolicy = policy);
                    }
                  },
                  child: const Column(
                    children: [
                      RadioListTile<CodeBlockPolicy>(
                        value: CodeBlockPolicy.skip,
                        title: Text('건너뛰기'),
                        subtitle: Text('“코드 블록 건너뜀”이라고 안내합니다.'),
                      ),
                      RadioListTile<CodeBlockPolicy>(
                        value: CodeBlockPolicy.readAloud,
                        title: Text('원문 읽기'),
                        subtitle: Text('코드를 줄 단위로 읽습니다.'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: FilledButton(
              key: const Key('settings-apply'),
              onPressed: () {
                Navigator.of(context).pop(
                  ReaderPreferences(
                    locale: _locale,
                    voiceId: _voiceId.isEmpty ? null : _voiceId,
                    speechRate: _speechRate,
                    pitch: _pitch,
                    codeBlockPolicy: _codeBlockPolicy,
                  ),
                );
              },
              child: const Text('설정 적용'),
            ),
          ),
        ],
      ),
    );
  }
}

final class _SliderSetting extends StatelessWidget {
  const _SliderSetting({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.minimum,
    required this.maximum,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double minimum;
  final double maximum;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      value: valueLabel,
      slider: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(valueLabel),
            ],
          ),
          Slider(
            value: value,
            min: minimum,
            max: maximum,
            divisions: divisions,
            label: valueLabel,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
