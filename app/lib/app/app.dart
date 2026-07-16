import 'package:flutter/material.dart';

import '../features/playback/domain/speech_engine.dart';
import '../features/playback/presentation/speech_spike_page.dart';

final class MarkdownVoiceApp extends StatelessWidget {
  const MarkdownVoiceApp({required this.speechEngine, super.key});

  final SpeechEngine speechEngine;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Markdown Voice',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4056A1)),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8EA2FF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: SpeechSpikePage(speechEngine: speechEngine),
    );
  }
}
