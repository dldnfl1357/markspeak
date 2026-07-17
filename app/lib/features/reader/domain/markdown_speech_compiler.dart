import 'dart:convert';
import 'dart:isolate';

import 'package:characters/characters.dart';
import 'package:crypto/crypto.dart';
import 'package:markdown/markdown.dart' as md;

import 'speech_segment.dart';

abstract interface class MarkdownSpeechCompiler {
  Future<List<SpeechSegment>> compile(
    String markdown,
    SpeechCompilationOptions options,
  );
}

typedef MarkdownCompilationRunner =
    Future<List<SpeechSegment>> Function(
      String markdown,
      SpeechCompilationOptions options,
    );

final class AstMarkdownSpeechCompiler implements MarkdownSpeechCompiler {
  const AstMarkdownSpeechCompiler({
    this.backgroundThresholdBytes = defaultBackgroundThresholdBytes,
    this.backgroundRunner = _compileInBackground,
  }) : assert(backgroundThresholdBytes > 0);

  static const defaultBackgroundThresholdBytes = 1024 * 1024;

  final int backgroundThresholdBytes;
  final MarkdownCompilationRunner backgroundRunner;

  @override
  Future<List<SpeechSegment>> compile(
    String markdown,
    SpeechCompilationOptions options,
  ) async {
    if (markdown.trim().isEmpty) {
      return const [];
    }

    final markdownBytes = utf8.encode(markdown);
    if (markdownBytes.length >= backgroundThresholdBytes) {
      return backgroundRunner(markdown, options);
    }
    return _compileSynchronously(
      markdown,
      options,
      markdownBytes: markdownBytes,
    );
  }
}

Future<List<SpeechSegment>> _compileInBackground(
  String markdown,
  SpeechCompilationOptions options,
) {
  return Isolate.run(() => _compileSynchronously(markdown, options));
}

List<SpeechSegment> _compileSynchronously(
  String markdown,
  SpeechCompilationOptions options, {
  List<int>? markdownBytes,
}) {
  final parser = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored);
  final nodes = parser.parse(_maskIgnoredSections(markdown));
  final emitter = _SegmentEmitter(
    source: markdown,
    documentHash: sha256
        .convert(markdownBytes ?? utf8.encode(markdown))
        .toString(),
    options: options,
  );
  for (final node in nodes) {
    emitter.visitBlock(node);
  }
  return List.unmodifiable(emitter.segments);
}

final class _SegmentEmitter {
  _SegmentEmitter({
    required this.source,
    required this.documentHash,
    required this.options,
  }) : _locator = _SourceLocator(source);

  final String source;
  final String documentHash;
  final SpeechCompilationOptions options;
  final List<SpeechSegment> segments = [];
  final _SourceLocator _locator;
  int _logicalBlockOrdinal = 0;

  void visitBlock(md.Node node) {
    if (node is md.Text) {
      _emitInlineNode(
        node,
        kind: SpeechSegmentKind.paragraph,
        pauseAfterMs: 350,
      );
      return;
    }
    if (node is! md.Element) {
      return;
    }

    final tag = node.tag.toLowerCase();
    if (_isHeading(tag)) {
      _emitInlineNode(node, kind: SpeechSegmentKind.heading, pauseAfterMs: 700);
      return;
    }

    switch (tag) {
      case 'p':
        _emitInlineNode(
          node,
          kind: SpeechSegmentKind.paragraph,
          pauseAfterMs: 350,
        );
      case 'ul':
      case 'ol':
        _emitList(node);
      case 'blockquote':
        _emitBlockquote(node);
      case 'pre':
        _emitCodeBlock(node);
      case 'table':
        _emitTable(node);
      case 'hr':
      case 'script':
      case 'style':
        return;
      case 'section':
      case 'div':
        for (final child in node.children ?? const <md.Node>[]) {
          visitBlock(child);
        }
      default:
        _emitInlineNode(
          node,
          kind: SpeechSegmentKind.paragraph,
          pauseAfterMs: 350,
        );
    }
  }

  void _emitInlineNode(
    md.Node node, {
    required SpeechSegmentKind kind,
    required int pauseAfterMs,
    String prefix = '',
  }) {
    final parts = _InlineCollector.collect(node);
    var prefixPending = prefix;
    for (final part in parts) {
      final text = '$prefixPending${part.text}';
      prefixPending = '';
      _emitLogical(
        text,
        kind: part.isImage ? SpeechSegmentKind.imageAlt : kind,
        hints: part.hints,
        pauseAfterMs: pauseAfterMs,
      );
    }
  }

  void _emitList(
    md.Element list, {
    SpeechSegmentKind itemKind = SpeechSegmentKind.listItem,
  }) {
    final ordered = list.tag == 'ol';
    final start = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    final items = (list.children ?? const <md.Node>[])
        .whereType<md.Element>()
        .where((child) => child.tag == 'li')
        .toList(growable: false);

    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final ownContent = (item.children ?? const <md.Node>[])
          .where(
            (child) =>
                child is! md.Element ||
                (child.tag != 'ul' && child.tag != 'ol'),
          )
          .toList(growable: false);
      final prefix = ordered && options.readOrderedListNumbers
          ? '${start + index}번 '
          : '';
      _emitInlineNode(
        md.Element('span', ownContent),
        kind: itemKind,
        pauseAfterMs: 250,
        prefix: prefix,
      );

      for (final child in item.children ?? const <md.Node>[]) {
        if (child is md.Element && (child.tag == 'ul' || child.tag == 'ol')) {
          _emitList(child, itemKind: itemKind);
        }
      }
    }
  }

  void _emitBlockquote(md.Element quote) {
    for (final child in quote.children ?? const <md.Node>[]) {
      if (child is md.Element && (child.tag == 'ul' || child.tag == 'ol')) {
        _emitList(child, itemKind: SpeechSegmentKind.quote);
      } else if (child is md.Element && child.tag == 'blockquote') {
        _emitBlockquote(child);
      } else if (child is md.Element && child.tag == 'pre') {
        _emitCodeBlock(child);
      } else {
        _emitInlineNode(
          child,
          kind: SpeechSegmentKind.quote,
          pauseAfterMs: 450,
        );
      }
    }
  }

  void _emitCodeBlock(md.Element pre) {
    final code = pre.textContent.trimRight();
    if (options.codeBlockPolicy == CodeBlockPolicy.skip) {
      _emitLogical(
        '코드 블록 건너뜀',
        kind: SpeechSegmentKind.code,
        hints: [code],
        pauseAfterMs: 450,
      );
      return;
    }

    for (final line in code.split(RegExp(r'\r?\n'))) {
      if (line.trim().isEmpty) {
        continue;
      }
      _emitLogical(
        line,
        kind: SpeechSegmentKind.code,
        hints: [line],
        pauseAfterMs: 300,
      );
    }
  }

  void _emitTable(md.Element table) {
    for (final row in _tableRows(table)) {
      final cells = (row.children ?? const <md.Node>[])
          .whereType<md.Element>()
          .where((cell) => cell.tag == 'th' || cell.tag == 'td');
      final cellTexts = <String>[];
      final hints = <String>[];
      for (final cell in cells) {
        final parts = _InlineCollector.collect(cell);
        final text = parts.map((part) => part.text).join(' ').trim();
        cellTexts.add(text.isEmpty ? '빈 칸' : text);
        hints.addAll(parts.expand((part) => part.hints));
      }
      if (cellTexts.isEmpty) {
        continue;
      }
      _emitLogical(
        cellTexts.join(', '),
        kind: SpeechSegmentKind.tableRow,
        hints: hints,
        pauseAfterMs: 400,
      );
    }
  }

  Iterable<md.Element> _tableRows(md.Node node) sync* {
    if (node is! md.Element) {
      return;
    }
    if (node.tag == 'tr') {
      yield node;
      return;
    }
    for (final child in node.children ?? const <md.Node>[]) {
      yield* _tableRows(child);
    }
  }

  void _emitLogical(
    String text, {
    required SpeechSegmentKind kind,
    required Iterable<String> hints,
    required int pauseAfterMs,
  }) {
    final normalized = _normalizeVisibleText(text);
    if (normalized.isEmpty) {
      return;
    }

    final range = _locator.locate(hints);
    final chunks = _chunkText(normalized, options.maxSegmentCharacters);
    final blockOrdinal = _logicalBlockOrdinal++;
    for (var index = 0; index < chunks.length; index++) {
      final chunk = chunks[index];
      segments.add(
        SpeechSegment(
          id:
              '$documentHash:${range.start}:${range.end}:'
              '${kind.name}:$blockOrdinal:$index',
          kind: kind,
          text: chunk,
          sourceStart: range.start,
          sourceEnd: range.end,
          ordinal: segments.length,
          pauseAfterMs: index == chunks.length - 1 ? pauseAfterMs : 120,
        ),
      );
    }
  }

  static bool _isHeading(String tag) {
    return tag.length == 2 &&
        tag.codeUnitAt(0) == 0x68 &&
        tag.codeUnitAt(1) >= 0x31 &&
        tag.codeUnitAt(1) <= 0x36;
  }
}

final class _InlineCollector {
  _InlineCollector._();

  final List<_InlinePart> _parts = [];
  final StringBuffer _text = StringBuffer();
  final List<String> _hints = [];

  static List<_InlinePart> collect(md.Node node) {
    final collector = _InlineCollector._().._visit(node);
    collector._flushText();
    return collector._parts;
  }

  void _visit(md.Node node) {
    if (node is md.Text) {
      _text.write(node.text);
      if (node.text.trim().isNotEmpty) {
        _hints.add(node.text);
      }
      return;
    }
    if (node is! md.Element) {
      return;
    }

    final tag = node.tag.toLowerCase();
    switch (tag) {
      case 'img':
        _flushText();
        final alt = _normalizeVisibleText(node.attributes['alt'] ?? '');
        if (alt.isNotEmpty) {
          _parts.add(
            _InlinePart(text: '이미지, $alt', isImage: true, hints: [alt]),
          );
        }
      case 'a':
        final rawLabel = _plainText(node.children ?? const <md.Node>[]);
        final href = node.attributes['href'] ?? '';
        final label = rawLabel.isEmpty || _looksLikeUrl(rawLabel)
            ? (_hostFromUrl(href.isEmpty ? rawLabel : href) ?? '')
            : rawLabel;
        if (label.isNotEmpty) {
          _text.write(label);
          _hints.add(rawLabel.isEmpty ? href : rawLabel);
        }
      case 'br':
        _text.write(' ');
      case 'script':
      case 'style':
      case 'input':
        return;
      default:
        for (final child in node.children ?? const <md.Node>[]) {
          _visit(child);
        }
    }
  }

  void _flushText() {
    final text = _normalizeVisibleText(_text.toString());
    if (text.isNotEmpty) {
      _parts.add(
        _InlinePart(text: text, isImage: false, hints: List.of(_hints)),
      );
    }
    _text.clear();
    _hints.clear();
  }

  static String _plainText(Iterable<md.Node> nodes) {
    final buffer = StringBuffer();

    void visit(md.Node node) {
      if (node is md.Text) {
        buffer.write(node.text);
      } else if (node is md.Element &&
          node.tag != 'img' &&
          node.tag != 'script' &&
          node.tag != 'style') {
        if (node.tag == 'br') {
          buffer.write(' ');
        }
        for (final child in node.children ?? const <md.Node>[]) {
          visit(child);
        }
      }
    }

    for (final node in nodes) {
      visit(node);
    }
    return _normalizeVisibleText(buffer.toString());
  }
}

final class _InlinePart {
  const _InlinePart({
    required this.text,
    required this.isImage,
    required this.hints,
  });

  final String text;
  final bool isImage;
  final List<String> hints;
}

final class _SourceLocator {
  _SourceLocator(this.source);

  final String source;
  int _cursor = 0;

  _SourceRange locate(Iterable<String> hints) {
    int? first;
    int? last;
    var searchFrom = _cursor;

    for (final hint in hints) {
      for (final candidate in _sourceCandidates(hint)) {
        final found = source.indexOf(candidate, searchFrom);
        if (found < 0) {
          continue;
        }
        first ??= found;
        last = found + candidate.length;
        searchFrom = last;
        break;
      }
    }

    if (first == null || last == null) {
      var start = _cursor.clamp(0, source.length);
      while (start < source.length && _isSourcePadding(source[start])) {
        start++;
      }
      var end = source.indexOf('\n', start);
      if (end < 0) {
        end = source.length;
      }
      first = start;
      last = end < start ? start : end;
    }

    _cursor = last.clamp(_cursor, source.length);
    return _SourceRange(first, last);
  }

  static Iterable<String> _sourceCandidates(String hint) sync* {
    final trimmed = hint.trim();
    if (trimmed.isEmpty) {
      return;
    }
    yield trimmed;

    final tokens =
        RegExp(
            r'[\p{L}\p{N}_-]{2,}',
            unicode: true,
          ).allMatches(trimmed).map((match) => match.group(0)!).toList()
          ..sort((a, b) => b.length.compareTo(a.length));
    yield* tokens;
  }

  static bool _isSourcePadding(String character) {
    return character.trim().isEmpty || '#>*_`~-+|'.contains(character);
  }
}

final class _SourceRange {
  const _SourceRange(this.start, this.end);

  final int start;
  final int end;
}

List<String> _chunkText(String text, int maximumCharacters) {
  final remaining = text.characters.toList(growable: true);
  final chunks = <String>[];

  while (remaining.length > maximumCharacters) {
    var boundary = _sentenceBoundary(remaining, maximumCharacters);
    if (boundary <= maximumCharacters ~/ 3) {
      boundary = _wordBoundary(remaining, maximumCharacters);
    }
    if (boundary <= 0) {
      boundary = maximumCharacters;
    }

    final chunk = remaining.sublist(0, boundary).join().trim();
    remaining.removeRange(0, boundary);
    while (remaining.isNotEmpty && remaining.first.trim().isEmpty) {
      remaining.removeAt(0);
    }
    if (chunk.isNotEmpty) {
      chunks.add(chunk);
    }
  }

  final tail = remaining.join().trim();
  if (tail.isNotEmpty) {
    chunks.add(tail);
  }
  return chunks;
}

int _sentenceBoundary(List<String> characters, int maximumCharacters) {
  var boundary = -1;
  for (var index = 0; index < maximumCharacters; index++) {
    final character = characters[index];
    if (!'.!?。！？'.contains(character)) {
      continue;
    }
    final nextIndex = index + 1;
    if (nextIndex == characters.length ||
        characters[nextIndex].trim().isEmpty) {
      boundary = nextIndex;
    }
  }
  return boundary;
}

int _wordBoundary(List<String> characters, int maximumCharacters) {
  for (var index = maximumCharacters - 1; index >= 0; index--) {
    if (characters[index].trim().isEmpty) {
      return index;
    }
  }
  return maximumCharacters;
}

String _normalizeVisibleText(String input) {
  var text = input
      .replaceAll(RegExp(r'<!--[\s\S]*?-->'), ' ')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
  text = text.replaceAllMapped(
    RegExp(r'\bhttps?://[^\s<>()]+', caseSensitive: false),
    (match) => _hostFromUrl(match.group(0)!) ?? '',
  );
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _looksLikeUrl(String value) {
  final normalized = value.trim().toLowerCase();
  return normalized.startsWith('http://') ||
      normalized.startsWith('https://') ||
      normalized.startsWith('www.');
}

String? _hostFromUrl(String value) {
  var candidate = value.trim();
  if (candidate.startsWith('www.')) {
    candidate = 'https://$candidate';
  }
  final uri = Uri.tryParse(candidate);
  if (uri == null || uri.host.isEmpty) {
    return null;
  }
  return uri.host.startsWith('www.') ? uri.host.substring(4) : uri.host;
}

String _maskIgnoredSections(String source) {
  final ranges = <_SourceRange>[];
  final frontMatter = _frontMatterRange(source);
  if (frontMatter != null) {
    ranges.add(frontMatter);
  }

  ranges.addAll(_ignoredHtmlRanges(source));

  if (ranges.isEmpty) {
    return source;
  }
  final masked = List<bool>.filled(source.length, false);
  for (final range in ranges) {
    for (var index = range.start; index < range.end; index++) {
      masked[index] = true;
    }
  }

  final result = StringBuffer();
  for (var index = 0; index < source.length; index++) {
    final codeUnit = source.codeUnitAt(index);
    if (masked[index] && codeUnit != 0x0A && codeUnit != 0x0D) {
      result.write(' ');
    } else {
      result.writeCharCode(codeUnit);
    }
  }
  return result.toString();
}

_SourceRange? _frontMatterRange(String source) {
  final lines = _sourceLines(source);
  if (lines.isEmpty ||
      lines.first.content.replaceFirst('\uFEFF', '') != '---') {
    return null;
  }

  var hasYamlKey = false;
  for (var index = 1; index < lines.length; index++) {
    final content = lines[index].content.trim();
    if (content == '---' || content == '...') {
      return hasYamlKey
          ? _SourceRange(lines.first.start, lines[index].end)
          : null;
    }
    if (content.indexOf(':') > 0) {
      hasYamlKey = true;
    }
  }
  return null;
}

Iterable<_SourceRange> _ignoredHtmlRanges(String source) sync* {
  final openingPattern = RegExp(
    r'<(script|style)\b[^>]*>',
    caseSensitive: false,
  );
  var searchStart = 0;
  while (searchStart < source.length) {
    final opening = _firstMatchFrom(openingPattern, source, searchStart);
    if (opening == null) {
      return;
    }
    final tag = opening.group(1)!;
    final closingPattern = RegExp(
      '</${RegExp.escape(tag)}\\s*>',
      caseSensitive: false,
    );
    final closing = _firstMatchFrom(closingPattern, source, opening.end);
    final end = closing?.end ?? source.length;
    yield _SourceRange(opening.start, end);
    searchStart = end;
  }
}

RegExpMatch? _firstMatchFrom(RegExp pattern, String source, int start) {
  final matches = pattern.allMatches(source, start).iterator;
  return matches.moveNext() ? matches.current : null;
}

List<_SourceLine> _sourceLines(String source) {
  final lines = <_SourceLine>[];
  var start = 0;
  while (start < source.length) {
    final newline = source.indexOf('\n', start);
    final end = newline < 0 ? source.length : newline + 1;
    var contentEnd = newline < 0 ? source.length : newline;
    if (contentEnd > start && source.codeUnitAt(contentEnd - 1) == 0x0D) {
      contentEnd--;
    }
    lines.add(
      _SourceLine(
        start: start,
        end: end,
        content: source.substring(start, contentEnd),
      ),
    );
    start = end;
  }
  return lines;
}

final class _SourceLine {
  const _SourceLine({
    required this.start,
    required this.end,
    required this.content,
  });

  final int start;
  final int end;
  final String content;
}
