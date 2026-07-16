enum SpeechSegmentKind {
  heading,
  paragraph,
  listItem,
  quote,
  code,
  tableRow,
  imageAlt,
}

final class SpeechSegment {
  const SpeechSegment({
    required this.id,
    required this.kind,
    required this.text,
    required this.sourceStart,
    required this.sourceEnd,
    required this.ordinal,
    required this.pauseAfterMs,
  }) : assert(id != ''),
       assert(text != ''),
       assert(sourceStart >= 0),
       assert(sourceEnd >= sourceStart),
       assert(ordinal >= 0),
       assert(pauseAfterMs >= 0);

  final String id;
  final SpeechSegmentKind kind;
  final String text;
  final int sourceStart;
  final int sourceEnd;
  final int ordinal;
  final int pauseAfterMs;
}

enum CodeBlockPolicy { skip, readAloud }

final class SpeechCompilationOptions {
  const SpeechCompilationOptions({
    this.maxSegmentCharacters = 280,
    this.codeBlockPolicy = CodeBlockPolicy.skip,
    this.readOrderedListNumbers = true,
  }) : assert(maxSegmentCharacters > 0);

  final int maxSegmentCharacters;
  final CodeBlockPolicy codeBlockPolicy;
  final bool readOrderedListNumbers;
}
