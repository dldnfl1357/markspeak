import 'dart:io';

import 'package:characters/characters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/features/reader/domain/markdown_speech_compiler.dart';
import 'package:markdown_voice/features/reader/domain/speech_segment.dart';

void main() {
  const compiler = AstMarkdownSpeechCompiler();

  Future<List<SpeechSegment>> compileFixture(
    String name, {
    SpeechCompilationOptions options = const SpeechCompilationOptions(),
  }) async {
    final markdown = await File('test/fixtures/$name').readAsString();
    return compiler.compile(markdown, options);
  }

  test(
    'plain paragraphs keep visible text and drop formatting controls',
    () async {
      final segments = await compileFixture('plain.md');

      expect(segments, hasLength(2));
      expect(
        segments.every(
          (segment) => segment.kind == SpeechSegmentKind.paragraph,
        ),
        isTrue,
      );
      expect(segments.first.text, contains('강조 기호'));
      expect(
        segments.map((segment) => segment.text).join(' '),
        isNot(contains('**')),
      );
      expect(
        segments.map((segment) => segment.text).join(' '),
        isNot(contains('~~')),
      );
    },
  );

  test(
    'headings and nested lists retain semantic order and numbering',
    () async {
      final segments = await compileFixture('headings-and-lists.md');
      final texts = segments.map((segment) => segment.text).toList();

      expect(segments.first.kind, SpeechSegmentKind.heading);
      expect(texts.take(5), [
        '시작하기',
        '첫 번째 항목',
        '중첩된 항목',
        '또 다른 중첩 항목',
        '두 번째 항목',
      ]);
      expect(texts, contains('3번 세 번째부터 시작하는 순서 항목'));
      expect(texts, contains('4번 다음 순서 항목'));
      expect(segments.last.kind, SpeechSegmentKind.heading);
    },
  );

  test('links read labels or hosts and images require alt text', () async {
    final segments = await compileFixture('links-images.md');
    final spoken = segments.map((segment) => segment.text).join(' ');

    expect(spoken, contains('사용자 안내서'));
    expect(spoken, contains('bare.example.org'));
    expect(spoken, contains('이미지, 푸른 산과 호수'));
    expect(spoken, isNot(contains('https://')));
    expect(spoken, isNot(contains('/a/very/long/path')));
    expect(spoken, isNot(contains('decorative.png')));
    expect(
      segments.where((segment) => segment.kind == SpeechSegmentKind.imageAlt),
      hasLength(1),
    );
  });

  test(
    'code blocks are skipped by default while inline code remains',
    () async {
      final segments = await compileFixture('code.md');
      final codeSegments = segments.where(
        (segment) => segment.kind == SpeechSegmentKind.code,
      );

      expect(segments.first.text, contains('flutter test'));
      expect(codeSegments, hasLength(2));
      expect(
        codeSegments.every((segment) => segment.text == '코드 블록 건너뜀'),
        isTrue,
      );
    },
  );

  test('read-aloud code policy emits non-empty source lines', () async {
    final segments = await compileFixture(
      'code.md',
      options: const SpeechCompilationOptions(
        codeBlockPolicy: CodeBlockPolicy.readAloud,
      ),
    );
    final code = segments
        .where((segment) => segment.kind == SpeechSegmentKind.code)
        .map((segment) => segment.text)
        .join(' ');

    expect(code, contains('void main()'));
    expect(code, contains("print('secret-looking sample');"));
    expect(code, contains('final indented = true;'));
  });

  test('tables become rows and preserve an explicit empty cell', () async {
    final segments = await compileFixture('table.md');
    final rows = segments.where(
      (segment) => segment.kind == SpeechSegmentKind.tableRow,
    );

    expect(rows, hasLength(3));
    expect(rows.first.text, '이름, 상태, 비고');
    expect(rows.last.text, contains('빈 칸'));
    expect(rows.map((row) => row.text).join(' '), isNot(contains('---')));
  });

  test(
    'YAML and unsafe HTML blocks are silent but safe text is spoken',
    () async {
      final segments = await compileFixture('frontmatter-html.md');
      final spoken = segments.map((segment) => segment.text).join(' ');

      expect(spoken, contains('사용자에게 보이는 안전한 HTML 텍스트입니다.'));
      expect(spoken, isNot(contains('title:')));
      expect(spoken, isNot(contains('인용된 키의 값도 읽지 않음')));
      expect(spoken, isNot(contains('비ASCII 키의 값도 읽지 않음')));
      expect(spoken, isNot(contains('비밀 스크립트')));
      expect(spoken, isNot(contains('스타일도 읽지 않음')));
      expect(spoken, isNot(contains('닫히지 않은 스크립트')));
      expect(spoken, isNot(contains('<strong>')));
    },
  );

  test('long Korean text is split at grapheme-safe maximums', () async {
    const maximum = 48;
    final segments = await compileFixture(
      'korean-long.md',
      options: const SpeechCompilationOptions(maxSegmentCharacters: maximum),
    );

    expect(segments.length, greaterThan(5));
    expect(
      segments.every((segment) => segment.text.characters.length <= maximum),
      isTrue,
    );
  });

  test('emoji, combining characters, CJK, and RTL text do not throw', () async {
    final segments = await compileFixture(
      'emoji-unicode.md',
      options: const SpeechCompilationOptions(maxSegmentCharacters: 20),
    );
    final spoken = segments.map((segment) => segment.text).join(' ');

    expect(spoken, contains('👨‍👩‍👧‍👦'));
    expect(spoken, contains('🇰🇷'));
    expect(spoken, contains('café'));
    expect(spoken, contains('العربية'));
    expect(
      segments.every((segment) => segment.text.characters.length <= 20),
      isTrue,
    );
  });

  test('empty fixture compiles to no segments', () async {
    expect(await compileFixture('empty.md'), isEmpty);
  });

  test('uses UTF-8 byte size to route threshold documents', () async {
    var backgroundCalls = 0;
    late String receivedMarkdown;
    late SpeechCompilationOptions receivedOptions;
    final thresholdCompiler = AstMarkdownSpeechCompiler(
      backgroundThresholdBytes: 6,
      backgroundRunner: (markdown, options) async {
        backgroundCalls++;
        receivedMarkdown = markdown;
        receivedOptions = options;
        return const [];
      },
    );
    const options = SpeechCompilationOptions(readOrderedListNumbers: false);

    await thresholdCompiler.compile('가나', options);

    expect(backgroundCalls, 1);
    expect(receivedMarkdown, '가나');
    expect(receivedOptions, same(options));
  });

  test('keeps documents below the threshold on the caller isolate', () async {
    var backgroundCalls = 0;
    final thresholdCompiler = AstMarkdownSpeechCompiler(
      backgroundThresholdBytes: 7,
      backgroundRunner: (markdown, options) async {
        backgroundCalls++;
        return const [];
      },
    );

    final segments = await thresholdCompiler.compile(
      '가나',
      const SpeechCompilationOptions(),
    );

    expect(backgroundCalls, 0);
    expect(segments.single.text, '가나');
  });

  test('background isolate preserves synchronous compiler results', () async {
    final markdown = await File(
      'test/fixtures/headings-and-lists.md',
    ).readAsString();
    const backgroundCompiler = AstMarkdownSpeechCompiler(
      backgroundThresholdBytes: 1,
    );
    const callerCompiler = AstMarkdownSpeechCompiler(
      backgroundThresholdBytes: 1024 * 1024,
    );

    final background = await backgroundCompiler.compile(
      markdown,
      const SpeechCompilationOptions(),
    );
    final caller = await callerCompiler.compile(
      markdown,
      const SpeechCompilationOptions(),
    );

    expect(background.length, caller.length);
    for (var index = 0; index < caller.length; index++) {
      expect(background[index].id, caller[index].id);
      expect(background[index].kind, caller[index].kind);
      expect(background[index].text, caller[index].text);
      expect(background[index].sourceStart, caller[index].sourceStart);
      expect(background[index].sourceEnd, caller[index].sourceEnd);
      expect(background[index].ordinal, caller[index].ordinal);
      expect(background[index].pauseAfterMs, caller[index].pauseAfterMs);
    }
  });

  test('large fixture preserves invariants and deterministic IDs', () async {
    final markdown = await File('test/fixtures/large.md').readAsString();
    const options = SpeechCompilationOptions(maxSegmentCharacters: 72);
    final first = await compiler.compile(markdown, options);
    final second = await compiler.compile(markdown, options);

    expect(first.length, greaterThan(10));
    expect(
      first.map((segment) => segment.id),
      second.map((segment) => segment.id),
    );
    for (var index = 0; index < first.length; index++) {
      final segment = first[index];
      expect(segment.text.trim(), isNotEmpty);
      expect(segment.text.characters.length, lessThanOrEqualTo(72));
      expect(segment.ordinal, index);
      expect(segment.sourceStart, inInclusiveRange(0, markdown.length));
      expect(
        segment.sourceEnd,
        inInclusiveRange(segment.sourceStart, markdown.length),
      );
    }
  });

  test('quotes are marked and horizontal rules are skipped', () async {
    final segments = await compileFixture('quotes.md');
    final quotes = segments.where(
      (segment) => segment.kind == SpeechSegmentKind.quote,
    );

    expect(quotes, hasLength(2));
    expect(quotes.first.text, isNot(contains('>')));
    expect(segments.last.text, contains('수평선은 건너뛰고'));
    expect(
      segments.map((segment) => segment.text).join(' '),
      isNot(contains('---')),
    );
  });
}
