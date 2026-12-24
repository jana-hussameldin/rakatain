import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path/path.dart' as p;
import 'package:rakatain/core/platform/services.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

// Services whose plugins work the same on Android, iOS and the web.

class DeviceAudioService implements AudioService {
  DeviceAudioService({this.localCopy}) {
    _player.playerStateStream.listen((_) => _emit());
    _player.positionStream.listen((_) => _emit());
    _player.currentIndexStream.listen((_) => _emit());
    _player.sequenceStateStream.listen((_) => _emit());
    _player.playbackEventStream.listen(
      (_) {},
      onError: (Object _, StackTrace _) {
        _error = true;
        _emit();
      },
    );
  }

  /// Where the platform can, an in-memory copy of a verse's recording.
  final Future<String?> Function(String url)? localCopy;

  final _player = AudioPlayer();
  final _status = StreamController<AudioStatus>.broadcast();
  int _queueId = 0;
  bool _error = false;
  Timer? _sleep;

  void _emit() {
    final state = _player.playerState;
    final media = _player.sequenceState.currentSource?.tag;
    final item = media is MediaItem ? media : null;
    _status.add(
      AudioStatus(
        playing: state.playing && state.processingState != ProcessingState.completed,
        loading: state.processingState == ProcessingState.loading || state.processingState == ProcessingState.buffering,
        index: _player.currentIndex,
        position: _player.position,
        duration: _player.duration,
        error: _error,
        tag: item?.id.split('#').first,
        artist: item?.artist,
      ),
    );
  }

  @override
  Stream<AudioStatus> get status => _status.stream;

  @override
  Future<void> setQueue(List<AudioQueueItem> items, {int start = 0, int repeatEach = 1}) async {
    if (items.isEmpty) return;
    _error = false;
    final queueId = ++_queueId;
    final entries = [
      for (final item in items)
        for (var i = 0; i < repeatEach; i++)
          (item.url, MediaItem(id: '${item.tag ?? item.url}#$i', title: item.title, artist: item.subtitle)),
    ];
    final sources = <AudioSource>[for (final (url, tag) in entries) AudioSource.uri(Uri.parse(url), tag: tag)];
    try {
      // The whole queue goes to the player, which moves from one verse to the
      // next on the same audio element. Safari only fetches media after a
      // play() call, so the web build does not preload.
      await _player.setAudioSources(sources, initialIndex: start.clamp(0, sources.length - 1), preload: !kIsWeb);
      if (localCopy != null && sources.length > 1) unawaited(_holdAhead(queueId, entries));
    } on PlayerInterruptedException {
      // A newer queue replaced this one before it finished loading.
    } on Exception {
      _error = true;
      _emit();
    }
  }

  /// On the web every verse is its own download, which left a pause between
  /// verses. The coming verses are fetched in order while one plays and swapped
  /// in as in-memory copies, so the next one starts the moment the last ends.
  Future<void> _holdAhead(int queueId, List<(String, MediaItem)> entries) async {
    final copy = localCopy!;
    for (var i = 0; i < entries.length; i++) {
      if (queueId != _queueId) return;
      final current = _player.currentIndex ?? 0;
      if (i <= current) continue;
      // Stay a few verses ahead rather than fetching a whole surah at once.
      while (queueId == _queueId && i - (_player.currentIndex ?? 0) > 4) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
      if (queueId != _queueId) return;
      final (url, tag) = entries[i];
      final local = await copy(url);
      if (local == null || queueId != _queueId || i <= (_player.currentIndex ?? 0)) continue;
      try {
        await _player.removeAudioSourceAt(i);
        await _player.insertAudioSource(i, AudioSource.uri(Uri.parse(local), tag: tag));
      } on Object {
        return;
      }
    }
  }

  @override
  Future<void> playAsset(String asset, {String? title}) async {
    _queueId++;
    _error = false;
    final tag = MediaItem(id: asset, title: title ?? p.basenameWithoutExtension(asset));
    // On the web an asset source is read whole and turned into a data address
    // before it can play, which takes long enough for Safari to refuse the
    // play() as no longer following the tap. The file is served next to the
    // app, so it is played from its address like any verse, without preload.
    final source = kIsWeb
        ? AudioSource.uri(Uri.base.resolve('assets/$asset'), tag: tag)
        : AudioSource.asset(asset, tag: tag);
    try {
      await _player.setAudioSource(source, preload: !kIsWeb);
    } on PlayerInterruptedException {
      return;
    } on Exception {
      _error = true;
      _emit();
      return;
    }
    unawaited(_player.play());
  }

  /// A local file on the device, or a blob URL from the recorder on the web.
  @override
  Future<void> playFile(String path) async {
    final tag = MediaItem(id: path, title: p.basename(path));
    final source = kIsWeb ? AudioSource.uri(Uri.parse(path), tag: tag) : AudioSource.file(path, tag: tag);
    await _player.setAudioSource(source);
    await _player.play();
  }

  @override
  Future<void> play() async {
    if (_player.processingState == ProcessingState.completed) {
      // Pressing play after the end starts the queue again from the top.
      await _player.seek(Duration.zero, index: 0);
    }
    unawaited(_player.play());
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> next() => _player.seekToNext();

  @override
  Future<void> previous() => _player.seekToPrevious();

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  void sleepAfter(Duration? duration) {
    _sleep?.cancel();
    if (duration != null) _sleep = Timer(duration, _player.pause);
  }
}

/// Recognition runs through the OS engine with on-device preferred where it is
/// supported; the audio is not uploaded by this app.
class DeviceSpeechService implements SpeechService {
  final _speech = SpeechToText();
  bool _ready = false;

  void Function(String words, bool done)? _onResult;
  String _words = '';
  bool _open = false;
  bool _blocked = false;
  SpeechMiss _miss = SpeechMiss.none;

  // Browsers take a BCP 47 tag; the native engines take an underscore.
  static const _locale = kIsWeb ? 'ar-EG' : 'ar_EG';
  static const _blockedErrors = {'not-allowed', 'service-not-allowed', 'audio-capture', 'error_permission'};

  @override
  SpeechMiss get lastMiss => _miss;

  @override
  Future<bool> available() async {
    if (_ready) return true;
    try {
      _ready = await _speech.initialize(onStatus: _status, onError: _error);
    } on PlatformException {
      _ready = false;
    }
    return _ready;
  }

  void _status(String status) {
    if (status == SpeechToText.doneStatus || status == SpeechToText.notListeningStatus) _finish();
  }

  void _error(SpeechRecognitionError error) {
    if (_blockedErrors.contains(error.errorMsg)) _blocked = true;
    _finish();
  }

  /// Browsers report every result as partial and may end a session on their
  /// own, so the session is closed here from whichever signal comes first.
  void _finish() {
    if (!_open) return;
    _open = false;
    final words = _words.trim();
    _miss = words.isNotEmpty
        ? SpeechMiss.none
        : _blocked
        ? SpeechMiss.blocked
        : SpeechMiss.silence;
    _onResult?.call(words, true);
  }

  @override
  Future<void> listen({
    required void Function(String words, bool done) onResult,
    Duration maxDuration = const Duration(seconds: 45),
  }) async {
    if (!await available()) return;
    if (_open) await _speech.cancel();
    _onResult = onResult;
    _words = '';
    _blocked = false;
    _miss = SpeechMiss.none;
    _open = true;
    try {
      await _speech.listen(
        onResult: (r) {
          if (!_open) return;
          _words = r.recognizedWords;
          if (r.finalResult) {
            _finish();
          } else {
            onResult(_words, false);
          }
        },
        listenOptions: SpeechListenOptions(
          listenFor: maxDuration,
          pauseFor: const Duration(seconds: 4),
          localeId: _locale,
          onDevice: false,
          partialResults: true,
          cancelOnError: true,
        ),
      );
    } on Object {
      _blocked = true;
      _finish();
    }
  }

  @override
  Future<void> stop() async {
    if (!_ready) return;
    await _speech.stop();
    // Stopping by hand closes the session with what was heard so far, even
    // when the engine sends no closing status.
    _finish();
  }
}

/// Reads app sentences such as the wake call. Quran text is never spoken by TTS.
class DeviceVoiceService implements VoiceService {
  final _tts = FlutterTts();
  String? _language;

  /// Egyptian Arabic where the device has it, otherwise any Arabic voice, so
  /// an iPhone without one does not read the text with an English voice.
  Future<String> _arabic() async {
    if (_language case final known?) return known;
    for (final candidate in const ['ar-EG', 'ar-SA', 'ar']) {
      try {
        if (await _tts.isLanguageAvailable(candidate) == true) return _language = candidate;
      } on Object {
        break;
      }
    }
    return _language = 'ar-SA';
  }

  @override
  Future<void> speak(String text, {bool slow = false}) async {
    // Finishes when the sentence has been read, so callers can show it playing.
    await _tts.awaitSpeakCompletion(true);
    await _tts.setLanguage(await _arabic());
    await _tts.setSpeechRate(slow ? 0.3 : 0.45);
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}
