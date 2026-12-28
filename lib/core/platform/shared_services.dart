import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path/path.dart' as p;
import 'package:rakatain/core/platform/services.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

// Services whose plugins work the same on Android, iOS and the web.

/// What the browser's own audio element reports: where it really is in the
/// recording and whether something outside the app, such as a phone call,
/// has paused it.
typedef MediaReading = ({Duration position, bool paused, bool ended, bool loaded});

class DeviceAudioService implements AudioService {
  DeviceAudioService({this.warm, this.probe}) {
    if (probe != null) Timer.periodic(const Duration(seconds: 1), (_) => _check());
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

  /// Where the platform needs it, fetches an upcoming verse ahead of time so
  /// it starts at once. The queue itself is never changed while it plays.
  final Future<void> Function(String url)? warm;

  /// The web build's view of the real audio element. The web player only
  /// learns of a pause it asked for itself, so without this a call that
  /// silenced the recording left the screen running as if it still played.
  final MediaReading? Function()? probe;

  int _silent = 0;

  void _check() {
    if (!_player.playing || _player.processingState != ProcessingState.ready) {
      _silent = 0;
      return;
    }
    final reading = probe!();
    if (reading != null && reading.paused && !reading.ended && reading.loaded) {
      if (++_silent >= 2) {
        _silent = 0;
        unawaited(_player.pause());
      }
    } else {
      _silent = 0;
    }
    _emit();
  }

  Duration get _position {
    final reading = probe?.call();
    return reading != null && reading.loaded && !reading.ended ? reading.position : _player.position;
  }

  final _player = AudioPlayer();
  final _status = StreamController<AudioStatus>.broadcast();
  int _queueId = 0;
  bool _error = false;
  Timer? _sleep;

  /// The latest status, handed to every new listener first so a screen opened
  /// mid-playback shows what is playing from its first frame.
  AudioStatus? _last;

  /// The item just asked for, reported until the player has switched to it,
  /// so no screen shows the previous recording while the new one loads.
  MediaItem? _pending;

  void _emit() {
    final state = _player.playerState;
    final media = _player.sequenceState.currentSource?.tag;
    final item = media is MediaItem ? media : null;
    final pending = _pending;
    if (pending != null && item?.id == pending.id) _pending = null;
    final status = pending != null && item?.id != pending.id
        ? AudioStatus(loading: !_error, error: _error, tag: pending.id.split('#').first, artist: pending.artist)
        : AudioStatus(
            playing: state.playing && state.processingState != ProcessingState.completed,
            loading:
                state.processingState == ProcessingState.loading || state.processingState == ProcessingState.buffering,
            index: _player.currentIndex,
            position: _position,
            duration: _player.duration,
            error: _error,
            tag: item?.id.split('#').first,
            artist: item?.artist,
          );
    _last = status;
    _status.add(status);
  }

  void _expect(MediaItem item) {
    _pending = item;
    _emit();
  }

  @override
  Stream<AudioStatus> get status => Stream<AudioStatus>.multi((listener) {
    final last = _last;
    if (last != null) listener.add(last);
    final sub = _status.stream.listen(listener.add, onError: listener.addError, onDone: listener.close);
    listener.onCancel = sub.cancel;
  });

  @override
  Future<void> setQueue(List<AudioQueueItem> items, {int start = 0, int repeatEach = 1, Duration? at}) async {
    if (items.isEmpty) return;
    _error = false;
    _broken = false;
    final queueId = ++_queueId;
    final entries = [
      for (final item in items)
        for (var i = 0; i < repeatEach; i++)
          (item.url, MediaItem(id: '${item.tag ?? item.url}#$i', title: item.title, artist: item.subtitle)),
    ];
    final first = start.clamp(0, entries.length - 1);
    final sources = <AudioSource>[for (final (url, tag) in entries) AudioSource.uri(Uri.parse(url), tag: tag)];
    _expect(entries[first].$2);
    try {
      // What played before is stopped first, so nothing of it can carry over
      // into the new queue: a finished recording still counts as playing, and
      // a play() after it restarted the old recording instead of the new one.
      await _player.stop();
      if (queueId != _queueId) return;
      // Safari only fetches media after a play() call, so the web build does
      // not preload. The whole queue is set at once and never edited while it
      // plays: changing it mid-play made the player lose its place.
      await _player.setAudioSources(sources, initialIndex: first, initialPosition: at, preload: !kIsWeb);
    } on PlayerInterruptedException {
      // A newer queue replaced this one before it finished loading.
      return;
    } on Exception {
      _error = true;
      _broken = true;
      _emit();
      return;
    }
    if (warm != null) {
      unawaited(
        _warmAhead(queueId, [for (final (url, tag) in entries) tag.id.startsWith('surah:') ? '' : url], first + 1),
      );
    }
  }

  /// How many verses past the one playing are fetched ahead.
  static const _ahead = 3;

  Future<void> _warmAhead(int queueId, List<String> urls, int from) async {
    final fetch = warm!;
    final done = <String>{};
    for (var i = from; i < urls.length; i++) {
      while (queueId == _queueId && i - (_player.currentIndex ?? 0) > _ahead) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      if (queueId != _queueId) return;
      final url = urls[i];
      if (!url.startsWith('https:') || !done.add(url)) continue;
      try {
        await fetch(url).timeout(const Duration(seconds: 15));
      } on Object {
        // The player streams it as usual.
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
    _expect(tag);
    _broken = false;
    try {
      await _player.stop();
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
    _queueId++;
    final tag = MediaItem(id: path, title: p.basename(path));
    final source = kIsWeb ? AudioSource.uri(Uri.parse(path), tag: tag) : AudioSource.file(path, tag: tag);
    _expect(tag);
    _broken = false;
    await _player.stop();
    await _player.setAudioSource(source);
    await _player.play();
  }

  /// The last queue asked for could not be set. Play then does nothing,
  /// rather than resume the recording that was there before it.
  bool _broken = false;

  @override
  Future<void> play() async {
    if (_broken) return;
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
