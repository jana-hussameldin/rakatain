import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:web/web.dart' as web;

// Browser versions of the device services. Anything a web page cannot do on
// its own, such as ringing an alarm, reports itself as unavailable instead of
// pretending to work.

class WebLocationService implements LocationService {
  @override
  Future<GeoPoint?> current() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
      );
      return GeoPoint(position.latitude, position.longitude);
    } on Object {
      return null;
    }
  }

  @override
  Stream<CompassReading>? compass() => _compass ??= _openCompass();

  Stream<CompassReading>? _compass;

  Stream<CompassReading>? _openCompass() {
    final bridge = _compassBridge;
    if (bridge == null) return null;
    late final StreamController<CompassReading> readings;
    JSFunction? listener;
    readings = StreamController<CompassReading>.broadcast(
      onListen: () {
        listener = ((web.Event event) {
          final detail = (event as web.CustomEvent).detail as _Heading?;
          if (detail == null) return;
          final accuracy = detail.accuracy.toDartDouble;
          readings.add(CompassReading(detail.heading.toDartDouble, accuracy < 0 ? null : accuracy));
        }).toJS;
        web.window.addEventListener('rakatain-heading', listener);
        bridge.start();
      },
      onCancel: () {
        bridge.stop();
        if (listener != null) web.window.removeEventListener('rakatain-heading', listener);
      },
    );
    return readings.stream;
  }

  @override
  bool get compassNeedsPermission => _compassBridge?.needsPermission().toDart ?? false;

  @override
  Future<bool> allowCompass() async {
    final bridge = _compassBridge;
    if (bridge == null) return false;
    try {
      return (await bridge.requestPermission().toDart).toDart;
    } on Object {
      return false;
    }
  }
}

/// Browsers give a page no way to wake the phone at a set time.
class WebAlarmService implements AlarmService {
  @override
  Future<void> init(void Function(int id) onRing) async {}

  @override
  Future<void> schedule(AlarmRequest request) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> stop(int id) async {}
}

/// A closed page cannot fire its own notifications, so the reminder plan is
/// handed to the push service: each reminder becomes a notification scheduled
/// for this browser's subscription. Calls are gathered for a moment and only
/// what changed since the last sync is sent; without a subscription nothing is.
class WebNotificationService implements NotificationService {
  static const _storeKey = 'rakatain.notices';
  static const _keysKey = 'rakatain.notices.keys';
  static const _settle = Duration(seconds: 2);

  final _wanted = <int, LocalNotice>{};
  final _dropped = <int>{};
  Timer? _timer;
  Future<void> _running = Future.value();

  @override
  Future<void> init(void Function(String? payload, String? action) onSelect) async {}

  @override
  Future<PermissionResult> requestPermission() async => PermissionResult.denied;

  @override
  Future<void> schedule(LocalNotice notice) async {
    // A browser has no pinned, counting notice; the page shows the countdown.
    if (notice.countdownTo != null) return;
    _wanted[notice.id] = notice;
    _dropped.remove(notice.id);
    _later();
  }

  @override
  Future<void> show(LocalNotice notice) async {}

  @override
  Future<bool?> enabled() async {
    try {
      if (web.Notification.permission != 'granted') return false;
      final bridge = _pushBridge;
      if (bridge == null) return false;
      return (await bridge.subscription().toDart).toDart.isNotEmpty;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> cancel(int id) async {
    _wanted.remove(id);
    _dropped.add(id);
    _later();
  }

  @override
  Future<void> cancelRange(int from, int to) async {
    for (final id in {..._sent().keys.map(int.parse), ..._wanted.keys}) {
      if (id >= from && id <= to) await cancel(id);
    }
  }

  int _retries = 0;

  void _later() {
    _retries = 0;
    _timer?.cancel();
    _timer = Timer(_settle, () => _running = _running.then((_) => _sync()));
  }

  Map<String, dynamic> _sent() {
    try {
      final raw = web.window.localStorage.getItem(_storeKey);
      return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
    } on Object {
      return {};
    }
  }

  void _save(Map<String, dynamic> sent) {
    try {
      web.window.localStorage.setItem(_storeKey, jsonEncode(sent));
    } on Object {
      // Private browsing: the next sync simply resends.
    }
  }

  /// The push service's duplicate guard: one key per reminder, kept in the
  /// browser and reused on every retry and by every open tab, so a request
  /// that timed out after the service had already scheduled it, or the same
  /// plan sent from two tabs, never schedules the reminder twice.
  Map<String, dynamic> _keys() {
    try {
      final raw = web.window.localStorage.getItem(_keysKey);
      return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
    } on Object {
      return {};
    }
  }

  void _saveKeys(Map<String, dynamic> keys) {
    try {
      web.window.localStorage.setItem(_keysKey, jsonEncode(keys));
    } on Object {
      // Private browsing: retries in this page still share the keys in memory.
    }
  }

  static final _random = math.Random.secure();

  static String _uuid() {
    final b = [for (var i = 0; i < 16; i++) _random.nextInt(256)];
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  static String _keyOf(LocalNotice n) => '${n.at.millisecondsSinceEpoch}|${n.title}|${n.body}|${n.payload}';

  Future<void> _sync() async {
    final wanted = Map.of(_wanted);
    final dropped = Set.of(_dropped);
    _wanted.clear();
    _dropped.clear();
    final bridge = _pushBridge;
    final subscription = bridge == null ? '' : (await bridge.subscription().toDart).toDart;
    if (subscription.isEmpty) {
      // Right after the reader allows notifications the push service takes a
      // few seconds to hand out a subscription. The plan waits for it instead
      // of being dropped until the next launch.
      _keep(wanted.values, dropped);
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final sent = _sent()..removeWhere((_, v) => ((v as Map)['at'] as int) < now);
    final remove = <String>[];
    final add = <LocalNotice>[];
    for (final id in dropped) {
      final old = sent.remove('$id') as Map?;
      if (old != null) remove.add(old['o'] as String);
    }
    for (final n in wanted.values) {
      final old = sent['${n.id}'] as Map?;
      if (old != null && old['k'] == _keyOf(n)) continue;
      if (old != null) remove.add(old['o'] as String);
      sent.remove('${n.id}');
      add.add(n);
    }
    if (remove.isEmpty && add.isEmpty) return _save(sent);

    // A reminder that was taken back gets a new key if it is planned again;
    // one still waiting keeps its key until its time has passed.
    final keys = _keys()..removeWhere((_, v) => ((v as Map)['at'] as int) < now);
    for (final id in {...dropped, for (final n in add) n.id}) {
      final prefix = '$id|';
      keys.removeWhere((k, _) => k.startsWith(prefix) && !add.any((n) => k == '$prefix${_keyOf(n)}'));
    }
    String keyFor(LocalNotice n) =>
        ((keys['${n.id}|${_keyOf(n)}'] ??= {'u': _uuid(), 'at': n.at.millisecondsSinceEpoch}) as Map)['u'] as String;
    for (final n in add) {
      keyFor(n);
    }
    _saveKeys(keys);

    // The service takes a limited number of changes per call, so a full plan
    // (prayers, companion, wird, habit) goes in several calls rather than
    // having its tail silently cut off. Soonest first, so a cut never costs the
    // next adhan.
    add.sort((a, b) => a.at.compareTo(b.at));
    const batch = 20;
    var done = 0;
    final unsent = <LocalNotice>[];
    try {
      for (var i = 0; i < math.max(add.length, remove.length); i += batch) {
        final part = add.skip(i).take(batch).toList();
        final response = await http
            .post(
              Uri.base.host.endsWith('vercel.app')
                  ? Uri.base.resolve('api/notices')
                  : Uri.parse('https://rakatain-website.vercel.app/api/notices'),
              headers: const {'content-type': 'application/json'},
              body: jsonEncode({
                'subscription': subscription,
                'remove': remove.skip(i).take(batch).toList(),
                'add': [
                  for (final n in part)
                    {
                      'at': n.at.millisecondsSinceEpoch,
                      'title': n.title,
                      'body': n.body,
                      'route': n.payload ?? '/home',
                      'key': keyFor(n),
                    },
                ],
              }),
            )
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200) throw StateError('${response.statusCode}');
        final ids = ((jsonDecode(response.body) as Map<String, dynamic>)['ids'] as List).cast<String>();
        for (final (j, n) in part.indexed) {
          if (j < ids.length && ids[j].isNotEmpty) {
            sent['${n.id}'] = {'k': _keyOf(n), 'o': ids[j], 'at': n.at.millisecondsSinceEpoch};
          } else if (n.at.millisecondsSinceEpoch > DateTime.now().millisecondsSinceEpoch) {
            unsent.add(n);
          }
        }
        done = i + batch;
        _save(sent);
      }
      _retries = 0;
      // The service ran out of time for some: they go again, under the same keys.
      if (unsent.isNotEmpty) _keep(unsent, const {});
    } on Object {
      // Offline, limited or the service is down: try what was not sent again.
      _keep(add.skip(done), dropped);
    }
  }

  /// Puts back what could not be sent and tries again, waiting longer each
  /// time, so a slow network or a busy service never loses the plan.
  void _keep(Iterable<LocalNotice> notices, Set<int> dropped) {
    for (final n in notices) {
      _wanted.putIfAbsent(n.id, () => n);
    }
    _dropped.addAll(dropped.where((id) => !_wanted.containsKey(id)));
    if (_retries >= 8) return;
    _retries++;
    _timer?.cancel();
    _timer = Timer(Duration(seconds: 5 << math.min(_retries, 6)), () => _running = _running.then((_) => _sync()));
  }
}

/// Records to an in-memory blob; the returned path is a blob URL the player
/// can open directly.
class WebRecorderService implements RecorderService {
  final _recorder = AudioRecorder();

  @override
  Future<bool> start(String name) async {
    if (!await _recorder.hasPermission()) return false;
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.wav), path: name);
    return true;
  }

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> discard(String path) async {}
}

/// Files the page creates stay in memory and are shared as data, since a
/// browser has no writable folder.
class WebExternalService implements ExternalService {
  final _files = <String, List<int>>{};

  @override
  Future<void> call(String number) => launchUrl(Uri(scheme: 'tel', path: number));

  @override
  Future<bool> open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !const {'https', 'http', 'geo', 'tel', 'mailto'}.contains(uri.scheme)) return false;
    return launchUrl(uri, webOnlyWindowName: '_blank');
  }

  @override
  Future<void> share(String text) async {
    await SharePlus.instance.share(ShareParams(text: forSystemFont(text)));
  }

  @override
  Future<void> shareFile(String path, {String? text}) async {
    final bytes = _files[path];
    if (bytes == null) return;
    final name = path.split('/').last;
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(Uint8List.fromList(bytes), name: name, mimeType: name.endsWith('.png') ? 'image/png' : null),
        ],
        fileNameOverrides: [name],
        text: text,
      ),
    );
  }

  /// A browser has no screen lock to ask for, so private spaces open directly.
  @override
  Future<bool> authenticate(String reason) async => true;

  @override
  Future<String> supportPath(String name) async => 'memory/$name';

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    _files[path] = List.of(bytes);
  }
}

/// The browser keeps the app and the recordings in Cache Storage; `sw.js`
/// answers from it when the network is gone, so playback needs no rewriting.
class WebOfflineStore implements OfflineStore {
  static const _app = 'rakatain-shell';
  static const _audio = 'rakatain-verse-audio';

  Future<web.Cache> _open(String name) => web.window.caches.open(name).toDart;

  String _absolute(String path) => web.URL(path, web.document.baseURI).href;

  /// Asks the browser not to clear saved copies when space runs low.
  void _keep() => unawaited(web.window.navigator.storage.persist().toDart);

  @override
  bool get appNeedsSaving => true;

  @override
  Future<bool> appSaved() async {
    if (!(await web.window.caches.has(_app).toDart).toDart) return false;
    return await (await _open(_app)).match(_absolute('main.dart.js').toJS).toDart != null;
  }

  @override
  Future<void> saveApp({void Function(int done, int total)? onProgress}) async {
    _keep();
    final listing = await web.window.fetch('offline-manifest.json'.toJS, web.RequestInit(cache: 'no-store')).toDart;
    if (!listing.ok) throw StateError('offline manifest unavailable: ${listing.status}');
    final paths = ((await listing.json().toDart) as JSArray<JSString>).toDart.map((p) => p.toDart).toList();
    final cache = await _open(_app);
    var done = 0;
    for (final path in paths) {
      final url = _absolute(path);
      final response = await web.window.fetch(url.toJS, web.RequestInit(cache: 'reload')).toDart;
      if (!response.ok) throw StateError('could not save $path: ${response.status}');
      await cache.put(url.toJS, response).toDart;
      onProgress?.call(++done, paths.length);
    }
  }

  @override
  Future<void> removeApp() => web.window.caches.delete(_app).toDart;

  @override
  Future<void> saveAudio(List<String> urls, {void Function(int done)? onProgress}) async {
    _keep();
    final cache = await _open(_audio);
    var done = 0;
    for (final url in urls) {
      if (await cache.match(url.toJS).toDart == null) {
        await cache.put(url.toJS, await _download(url)).toDart;
      }
      onProgress?.call(++done);
    }
  }

  /// Readable when the host allows it; otherwise kept as an opaque copy,
  /// which the worker can still hand to the audio element.
  Future<web.Response> _download(String url) async {
    try {
      final response = await web.window.fetch(url.toJS).toDart;
      if (response.ok) return response;
      throw StateError('download failed: ${response.status}');
    } on StateError {
      rethrow;
    } on Object {
      return web.window.fetch(url.toJS, web.RequestInit(mode: 'no-cors')).toDart;
    }
  }

  @override
  Future<void> removeAudio(List<String> urls) async {
    final cache = await _open(_audio);
    for (final url in urls) {
      await cache.delete(url.toJS).toDart;
    }
  }

  @override
  Future<String> resolve(String url) async => url;
}

/// Talks to the small install bridge in index.html, which catches the
/// browser's install offer before the app has started.
class WebInstallService implements InstallService {
  WebInstallService() {
    web.window.addEventListener('rakatain-install', ((web.Event _) => _changes.add(mode)).toJS);
  }

  final _changes = StreamController<InstallMode>.broadcast();

  @override
  Stream<InstallMode> get changes => _changes.stream;

  @override
  InstallMode get mode => switch (_installBridge?.mode().toDart) {
    'installed' => InstallMode.installed,
    'prompt' => InstallMode.prompt,
    'ios' => InstallMode.shareSheet,
    _ => InstallMode.unavailable,
  };

  @override
  Future<bool> install() async {
    final bridge = _installBridge;
    if (bridge == null) return false;
    try {
      return (await bridge.prompt().toDart).toDart;
    } on Object {
      return false;
    }
  }
}

@JS('rakatainInstall')
external _InstallBridge? get _installBridge;

extension type _InstallBridge(JSObject _) implements JSObject {
  external JSString mode();
  external JSPromise<JSBoolean> prompt();
}

void clearLaunchQuery() {
  final location = web.window.location;
  if (location.search.isEmpty) return;
  web.window.history.replaceState(null, '', '${location.pathname}${location.hash}');
}

class WebPushService implements PushService {
  @override
  bool get supported => _pushBridge?.supported().toDart ?? false;

  @override
  Future<String?> subscribe(String publicKey) async {
    final bridge = _pushBridge;
    if (bridge == null) return null;
    final result = (await bridge.subscribe().toDart).toDart;
    return result.isEmpty ? null : result;
  }

  @override
  Future<String?> unsubscribe() async {
    final bridge = _pushBridge;
    if (bridge == null) return null;
    final endpoint = (await bridge.unsubscribe().toDart).toDart;
    return endpoint.isEmpty ? null : endpoint;
  }

  @override
  Future<void> identify(String userId) async {
    final bridge = _pushBridge;
    if (bridge != null) await bridge.identify(userId.toJS).toDart;
  }

  @override
  Future<String?> backup(String publicKey) async {
    final bridge = _pushBridge;
    if (bridge == null || publicKey.isEmpty) return null;
    final json = (await bridge.backup(publicKey.toJS).toDart).toDart;
    return json.isEmpty ? null : json;
  }

  @override
  String get timeZone => _pushBridge?.timeZone().toDart ?? '';
}

@JS('rakatainPush')
external _PushBridge? get _pushBridge;

extension type _PushBridge(JSObject _) implements JSObject {
  external JSBoolean supported();
  external JSPromise<JSString> subscribe();
  external JSPromise<JSString> unsubscribe();
  external JSPromise<JSString> subscription();
  external JSPromise<JSString> identify(JSString id);
  external JSString timeZone();
  external JSPromise<JSString> backup(JSString publicKey);
}

@JS('rakatainCompass')
external _CompassBridge? get _compassBridge;

extension type _CompassBridge(JSObject _) implements JSObject {
  external JSBoolean needsPermission();
  external JSPromise<JSBoolean> requestPermission();
  external void start();
  external void stop();
}

extension type _Heading(JSObject _) implements JSObject {
  external JSNumber get heading;
  external JSNumber get accuracy;
}

final _audioCopies = <String, String>{};

const _verseHost = 'https://cdn.islamic.network/quran/audio/';

/// The recording from its host, or, where the browser refuses to read it
/// across origins, through the site's own address for the same file.
Future<http.Response?> _fetchVerse(String url) async {
  Future<http.Response?> get(Uri address) async {
    final response = await http.get(address).timeout(const Duration(seconds: 25));
    return response.statusCode == 200 && response.bodyBytes.isNotEmpty ? response : null;
  }

  try {
    return await get(Uri.parse(url));
  } on Object {
    if (!url.startsWith(_verseHost)) return null;
    return get(Uri.base.resolve('/verse-audio/${url.substring(_verseHost.length)}'));
  }
}

/// Fetches a verse recording once and keeps it as an in-memory address, so
/// the player starts it at once instead of opening a new download between
/// verses. Null when the recording cannot be fetched; the player then keeps
/// the web address.
Future<String?> webAudioCopy(String url) async {
  if (_audioCopies[url] case final known?) return known;
  try {
    final response = await _fetchVerse(url);
    if (response == null) return null;
    final blob = web.Blob([response.bodyBytes.toJS].toJS, web.BlobPropertyBag(type: 'audio/mpeg'));
    final local = web.URL.createObjectURL(blob);
    // A long session keeps the latest few hundred verses; older copies are
    // released. A verse still queued with an old copy is fetched again.
    if (_audioCopies.length >= 300) {
      final oldest = _audioCopies.keys.first;
      web.URL.revokeObjectURL(_audioCopies.remove(oldest)!);
    }
    return _audioCopies[url] = local;
  } on Object {
    return null;
  }
}
