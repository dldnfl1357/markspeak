import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers.dart';
import '../../playback/application/playback_session.dart';
import '../../playback/domain/playback_progress.dart';
import '../../playback/domain/playback_state.dart';
import '../../playback/domain/speech_engine.dart';
import '../../settings/domain/reader_preferences.dart';
import '../domain/markdown_speech_compiler.dart';
import '../domain/speech_segment.dart';
import 'reader_view_state.dart';

final readerControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ReaderController, ReaderViewState, String>(ReaderController.new);

final class ReaderController extends AsyncNotifier<ReaderViewState> {
  ReaderController(this.documentId);

  final String documentId;
  PlaybackSession? _session;
  StreamSubscription<PlaybackState>? _stateSubscription;
  AppLifecycleListener? _lifecycleListener;

  @override
  Future<ReaderViewState> build() async {
    ref.onDispose(() {
      _lifecycleListener?.dispose();
      _lifecycleListener = null;
      unawaited(_disposeSession());
    });

    final repositoryFuture = ref.read(documentRepositoryProvider.future);
    final preferencesStore = ref.read(readerPreferencesStoreProvider);
    final compiler = ref.read(markdownSpeechCompilerProvider);
    final engineFactory = ref.read(speechEngineFactoryProvider);

    final repository = await repositoryFuture;
    _ensureMounted();
    final openedDocument = await repository.openDocument(documentId);
    _ensureMounted();
    var preferences = await preferencesStore.load();
    _ensureMounted();
    final segments = await _compile(
      compiler,
      openedDocument.markdown,
      preferences.codeBlockPolicy,
    );

    _ensureMounted();

    final engine = engineFactory();
    final session = PlaybackSession(engine: engine, progressStore: repository);
    _session = session;

    var voicesLoadFailed = false;
    List<InstalledVoice> voices;
    try {
      voices = await engine.getInstalledVoices();
      voices = List.of(voices)
        ..sort((left, right) {
          final localeComparison = left.locale.compareTo(right.locale);
          return localeComparison != 0
              ? localeComparison
              : left.name.compareTo(right.name);
        });
    } catch (_) {
      voices = const [];
      voicesLoadFailed = true;
    }
    _ensureMounted();

    await session.open(
      documentId: documentId,
      segments: segments,
      voiceConfiguration: preferences.toVoiceConfiguration(),
      initialSegmentIndex: _initialSegmentIndex(
        openedDocument.progress,
        segments.length,
      ),
    );
    _ensureMounted();

    String? settingsErrorCode;
    if (session.state.voiceFallbackApplied) {
      preferences = preferences.copyWith(clearVoiceId: true);
      try {
        await preferencesStore.save(preferences);
      } catch (_) {
        settingsErrorCode = 'settings_save_failed';
      }
    }

    _ensureMounted();
    _lifecycleListener = AppLifecycleListener(
      onStateChange: _onAppLifecycleState,
    );
    _stateSubscription = session.states.listen(_onPlaybackState);
    return ReaderViewState(
      openedDocument: openedDocument,
      segments: segments,
      playback: session.state,
      preferences: preferences,
      voices: List.unmodifiable(voices),
      voicesLoadFailed: voicesLoadFailed,
      settingsErrorCode: settingsErrorCode,
    );
  }

  Future<void> playOrPause() async {
    final session = _session;
    if (session == null) {
      return;
    }
    switch (session.state.status) {
      case PlaybackStatus.playing:
        await session.pause();
      case PlaybackStatus.paused:
        await session.resume();
      case PlaybackStatus.ready:
      case PlaybackStatus.completed:
      case PlaybackStatus.error:
        await session.play();
      case PlaybackStatus.idle:
      case PlaybackStatus.loading:
        return;
    }
  }

  Future<void> stop() async => _session?.stop();

  Future<void> next() async => _session?.next();

  Future<void> previous() async => _session?.previous();

  Future<bool> applyPreferences(ReaderPreferences nextPreferences) async {
    final current = state.value;
    final session = _session;
    if (current == null || session == null || current.isApplyingSettings) {
      return false;
    }
    final preferencesStore = ref.read(readerPreferencesStoreProvider);
    final compiler = ref.read(markdownSpeechCompilerProvider);

    state = AsyncData(
      current.copyWith(isApplyingSettings: true, settingsErrorCode: null),
    );
    if (!_isCurrentSession(session)) {
      return false;
    }

    List<SpeechSegment> segments;
    try {
      segments =
          nextPreferences.codeBlockPolicy == current.preferences.codeBlockPolicy
          ? current.segments
          : await _compile(
              compiler,
              current.openedDocument.markdown,
              nextPreferences.codeBlockPolicy,
            );
    } catch (_) {
      if (!_isCurrentSession(session)) {
        return false;
      }
      state = AsyncData(
        current.copyWith(
          isApplyingSettings: false,
          settingsErrorCode: 'document_compile_failed',
        ),
      );
      return false;
    }
    if (!_isCurrentSession(session)) {
      return false;
    }

    final initialSegmentIndex = segments.isEmpty
        ? 0
        : math.min(current.playback.segmentIndex, segments.length - 1);
    await session.open(
      documentId: documentId,
      segments: segments,
      voiceConfiguration: nextPreferences.toVoiceConfiguration(),
      initialSegmentIndex: initialSegmentIndex,
    );
    if (!_isCurrentSession(session)) {
      return false;
    }

    if (session.state.status == PlaybackStatus.error) {
      state = AsyncData(
        current.copyWith(
          segments: segments,
          playback: session.state,
          isApplyingSettings: false,
          settingsErrorCode: session.state.errorCode,
        ),
      );
      return false;
    }

    var effectivePreferences = nextPreferences;
    if (session.state.voiceFallbackApplied) {
      effectivePreferences = nextPreferences.copyWith(clearVoiceId: true);
    }

    String? settingsErrorCode;
    try {
      await preferencesStore.save(effectivePreferences);
    } catch (_) {
      if (!_isCurrentSession(session)) {
        return false;
      }
      settingsErrorCode = 'settings_save_failed';
    }
    if (!_isCurrentSession(session)) {
      return false;
    }

    state = AsyncData(
      current.copyWith(
        segments: segments,
        playback: session.state,
        preferences: effectivePreferences,
        isApplyingSettings: false,
        settingsErrorCode: settingsErrorCode,
      ),
    );
    return settingsErrorCode == null;
  }

  static Future<List<SpeechSegment>> _compile(
    MarkdownSpeechCompiler compiler,
    String markdown,
    CodeBlockPolicy codeBlockPolicy,
  ) {
    return compiler.compile(
      markdown,
      SpeechCompilationOptions(codeBlockPolicy: codeBlockPolicy),
    );
  }

  void _onPlaybackState(PlaybackState playback) {
    final current = state.value;
    if (current == null) {
      return;
    }
    state = AsyncData(current.copyWith(playback: playback));
  }

  void _onAppLifecycleState(AppLifecycleState state) {
    final session = _session;
    if (session == null) {
      return;
    }
    final lifecycle = switch (state) {
      AppLifecycleState.resumed => PlaybackLifecycle.foreground,
      AppLifecycleState.inactive => PlaybackLifecycle.inactive,
      AppLifecycleState.hidden ||
      AppLifecycleState.paused => PlaybackLifecycle.background,
      AppLifecycleState.detached => PlaybackLifecycle.detached,
    };
    unawaited(_applyPlaybackLifecycle(session, lifecycle));
  }

  Future<void> _applyPlaybackLifecycle(
    PlaybackSession session,
    PlaybackLifecycle lifecycle,
  ) async {
    try {
      await session.handleLifecycle(lifecycle);
    } on StateError {
      // A queued lifecycle callback can race auto-disposal of the reader.
    }
  }

  Future<void> _disposeSession() async {
    await _stateSubscription?.cancel();
    _stateSubscription = null;
    final session = _session;
    _session = null;
    await session?.dispose();
  }

  void _ensureMounted() {
    if (!ref.mounted) {
      throw StateError('reader_disposed');
    }
  }

  bool _isCurrentSession(PlaybackSession session) {
    return ref.mounted && identical(_session, session);
  }

  static int _initialSegmentIndex(
    PlaybackProgress? progress,
    int segmentCount,
  ) {
    if (progress == null || progress.completed || segmentCount == 0) {
      return 0;
    }
    return math.min(progress.segmentIndex, segmentCount - 1);
  }
}
