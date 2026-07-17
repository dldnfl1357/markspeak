import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:markdown_voice/features/reader/domain/markdown_speech_compiler.dart';
import 'package:markdown_voice/features/reader/domain/speech_segment.dart';

const _bytesPerMebibyte = 1024 * 1024;
const _heartbeatInterval = Duration(milliseconds: 10);

Future<void> main(List<String> arguments) async {
  final configuration = _parseArguments(arguments);
  if (configuration == null) {
    return;
  }
  const compiler = AstMarkdownSpeechCompiler();

  await compiler.compile(
    _representativeMarkdown(32 * 1024),
    const SpeechCompilationOptions(),
  );

  stdout.writeln(
    jsonEncode({
      'benchmark': 'markdown_speech_compiler',
      'dart_version': Platform.version.split(' ').first,
      'sizes_mib': configuration.sizesInMib,
      'heartbeat_interval_ms': _heartbeatInterval.inMilliseconds,
      'max_compile_ms': configuration.maximumCompileMilliseconds,
      'max_event_loop_delay_ms':
          configuration.maximumEventLoopDelayMilliseconds,
    }),
  );

  var budgetExceeded = false;
  for (final sizeInMib in configuration.sizesInMib) {
    final markdown = _representativeMarkdown(sizeInMib * _bytesPerMebibyte);
    final result = await _measureCompile(compiler, markdown);
    final compileMilliseconds = result.compileDuration.inMicroseconds / 1000;
    final eventLoopDelayMilliseconds =
        result.maximumEventLoopDelay.inMicroseconds / 1000;
    stdout.writeln(
      jsonEncode({
        'size_mib': sizeInMib,
        'markdown_bytes': utf8.encode(markdown).length,
        'segments': result.segments.length,
        'compile_ms': compileMilliseconds,
        'max_event_loop_delay_ms': eventLoopDelayMilliseconds,
      }),
    );

    if (configuration.maximumCompileMilliseconds case final budget?
        when compileMilliseconds > budget) {
      stderr.writeln(
        '$sizeInMib MiB compile took ${compileMilliseconds.toStringAsFixed(3)} '
        'ms, exceeding the ${budget.toStringAsFixed(3)} ms budget.',
      );
      budgetExceeded = true;
    }
    if (configuration.maximumEventLoopDelayMilliseconds case final budget?
        when eventLoopDelayMilliseconds > budget) {
      stderr.writeln(
        '$sizeInMib MiB maximum event-loop delay was '
        '${eventLoopDelayMilliseconds.toStringAsFixed(3)} ms, exceeding the '
        '${budget.toStringAsFixed(3)} ms budget.',
      );
      budgetExceeded = true;
    }
  }

  if (budgetExceeded) {
    exitCode = 1;
  }
}

_BenchmarkConfiguration? _parseArguments(List<String> arguments) {
  var sizes = const [1, 5];
  double? maximumCompileMilliseconds;
  double? maximumEventLoopDelayMilliseconds;

  for (final argument in arguments) {
    if (argument.startsWith('--sizes-mib=')) {
      final values = argument
          .substring('--sizes-mib='.length)
          .split(',')
          .map(int.tryParse)
          .toList(growable: false);
      if (values.isEmpty ||
          values.any((value) => value == null || value <= 0)) {
        return _invalidArguments(
          'Every size must be a positive integer MiB value.',
        );
      }
      sizes = values.cast<int>();
      continue;
    }

    if (argument.startsWith('--max-compile-ms=')) {
      maximumCompileMilliseconds = _positiveDoubleArgument(
        argument,
        '--max-compile-ms=',
      );
      if (maximumCompileMilliseconds == null) {
        return _invalidArguments(
          'The compile budget must be a positive number.',
        );
      }
      continue;
    }

    if (argument.startsWith('--max-event-loop-delay-ms=')) {
      maximumEventLoopDelayMilliseconds = _positiveDoubleArgument(
        argument,
        '--max-event-loop-delay-ms=',
      );
      if (maximumEventLoopDelayMilliseconds == null) {
        return _invalidArguments(
          'The event-loop delay budget must be a positive number.',
        );
      }
      continue;
    }

    return _invalidArguments('Unknown argument: $argument');
  }

  return _BenchmarkConfiguration(
    sizesInMib: sizes,
    maximumCompileMilliseconds: maximumCompileMilliseconds,
    maximumEventLoopDelayMilliseconds: maximumEventLoopDelayMilliseconds,
  );
}

double? _positiveDoubleArgument(String argument, String prefix) {
  final value = double.tryParse(argument.substring(prefix.length));
  return value != null && value.isFinite && value > 0 ? value : null;
}

_BenchmarkConfiguration? _invalidArguments(String message) {
  stderr.writeln(message);
  stderr.writeln(
    'Usage: dart run tool/benchmark_large_document.dart '
    '[--sizes-mib=1,5] [--max-compile-ms=5000] '
    '[--max-event-loop-delay-ms=250]',
  );
  exitCode = 64;
  return null;
}

final class _BenchmarkConfiguration {
  const _BenchmarkConfiguration({
    required this.sizesInMib,
    required this.maximumCompileMilliseconds,
    required this.maximumEventLoopDelayMilliseconds,
  });

  final List<int> sizesInMib;
  final double? maximumCompileMilliseconds;
  final double? maximumEventLoopDelayMilliseconds;
}

Future<_CompileMeasurement> _measureCompile(
  MarkdownSpeechCompiler compiler,
  String markdown,
) async {
  final clock = Stopwatch()..start();
  var previousHeartbeat = clock.elapsed;
  var maximumDelay = Duration.zero;
  final heartbeat = Timer.periodic(_heartbeatInterval, (_) {
    final now = clock.elapsed;
    final delay = now - previousHeartbeat - _heartbeatInterval;
    if (delay > maximumDelay) {
      maximumDelay = delay;
    }
    previousHeartbeat = now;
  });

  try {
    await Future<void>.delayed(_heartbeatInterval * 2);
    final startedAt = clock.elapsed;
    final segments = await compiler.compile(
      markdown,
      const SpeechCompilationOptions(),
    );
    final compileDuration = clock.elapsed - startedAt;
    await Future<void>.delayed(_heartbeatInterval * 2);

    return _CompileMeasurement(
      segments: segments,
      compileDuration: compileDuration,
      maximumEventLoopDelay: maximumDelay,
    );
  } finally {
    heartbeat.cancel();
  }
}

String _representativeMarkdown(int targetBytes) {
  const block = '''
## 큰 문서 성능 절

이 문단은 한국어와 English text, [표시용 링크](https://example.invalid/private/path), `inline code`를 섞어 AST 파싱과 발화 세그먼트 생성을 반복해서 측정합니다. 원문이나 경로는 출력하지 않습니다.

- 첫 번째 목록 항목은 구조 순서를 확인합니다.
- 두 번째 목록 항목은 이벤트 루프 응답성을 확인합니다.

> 인용문도 일반 문단과 다른 쉼표 힌트로 변환합니다.

''';
  final blockBytes = utf8.encode(block).length;
  final repeatedBlocks = targetBytes ~/ blockBytes;
  final buffer = StringBuffer();
  for (var index = 0; index < repeatedBlocks; index++) {
    buffer.write(block);
  }

  final bytesWritten = repeatedBlocks * blockBytes;
  final remainingBytes = targetBytes - bytesWritten;
  if (remainingBytes > 0) {
    buffer.write('x'.padRight(remainingBytes, 'x'));
  }

  final markdown = buffer.toString();
  assert(utf8.encode(markdown).length == targetBytes);
  return markdown;
}

final class _CompileMeasurement {
  const _CompileMeasurement({
    required this.segments,
    required this.compileDuration,
    required this.maximumEventLoopDelay,
  });

  final List<SpeechSegment> segments;
  final Duration compileDuration;
  final Duration maximumEventLoopDelay;
}
