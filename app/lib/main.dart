import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'features/playback/data/flutter_tts_speech_engine.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MarkdownVoiceApp(speechEngine: FlutterTtsSpeechEngine()));
}
