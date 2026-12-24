import 'dart:async';
import 'dart:convert';

import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/platform/services.dart';

/// One reminder as the reader got it, or would have got it with notifications
/// on: the day, the time, what it said and where it leads.
class InboxNotice {
  const InboxNotice({required this.id, required this.at, required this.title, required this.body, this.route});

  factory InboxNotice.fromJson(Map<String, dynamic> j) => InboxNotice(
    id: j['i'] as int,
    at: DateTime.fromMillisecondsSinceEpoch(j['t'] as int),
    title: j['h'] as String,
    body: j['b'] as String,
    route: j['r'] as String?,
  );

  final int id;
  final DateTime at;
  final String title;
  final String body;
  final String? route;

  Map<String, dynamic> toJson() => {'i': id, 't': at.millisecondsSinceEpoch, 'h': title, 'b': body, 'r': route};
}

/// Keeps a copy of every reminder the app plans, so the app has its own
/// notifications page. Whatever the phone did with a reminder, permission or
/// none, battery saver or not, the reader still finds it here at its time.
class NoticeInbox implements NotificationService {
  NoticeInbox(this._inner, this._store);

  final NotificationService _inner;
  final AppStore _store;

  static const _key = 'notice_inbox';
  static const _keepDays = 21;
  static const _limit = 600;

  final Map<String, InboxNotice> _items = {};
  Future<void>? _loading;
  Timer? _saveTimer;

  static String _slot(int id, DateTime at) => '$id@${at.millisecondsSinceEpoch}';

  Future<void> _load() => _loading ??= () async {
    try {
      final raw = await _store.setting(_key);
      if (raw == null) return;
      for (final j in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) {
        final n = InboxNotice.fromJson(j);
        _items[_slot(n.id, n.at)] = n;
      }
    } on Object {
      // A damaged copy only costs the history; new reminders still land.
    }
  }();

  void _saveSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), () => unawaited(_save()));
  }

  Future<void> _save() async {
    final since = DateTime.now().subtract(const Duration(days: _keepDays));
    final kept = _items.values.where((n) => n.at.isAfter(since)).toList()..sort((a, b) => b.at.compareTo(a.at));
    _items
      ..clear()
      ..addEntries(kept.take(_limit).map((n) => MapEntry(_slot(n.id, n.at), n)));
    await _store.setSetting(_key, jsonEncode([for (final n in _items.values) n.toJson()]));
  }

  Future<void> _record(LocalNotice notice) async {
    if (notice.countdownTo != null || notice.channel == 'countdown') return;
    await _load();
    // A notice planned again for the same moment replaces its older copy.
    _items[_slot(notice.id, notice.at)] = InboxNotice(
      id: notice.id,
      at: notice.at,
      title: notice.title,
      body: notice.body,
      route: notice.payload,
    );
    _saveSoon();
  }

  /// Taking back a reminder removes only its future copies: what already
  /// reached the reader stays in the history.
  Future<void> _forget(bool Function(int id) match) async {
    await _load();
    final now = DateTime.now();
    _items.removeWhere((_, n) => match(n.id) && n.at.isAfter(now));
    _saveSoon();
  }

  /// Reminders whose time has come, newest first.
  Future<List<InboxNotice>> delivered() async {
    await _load();
    final now = DateTime.now();
    return _items.values.where((n) => !n.at.isAfter(now)).toList()..sort((a, b) => b.at.compareTo(a.at));
  }

  /// Reminders still to come today and tomorrow, soonest first.
  Future<List<InboxNotice>> upcoming() async {
    await _load();
    final now = DateTime.now();
    final until = DateTime(now.year, now.month, now.day + 2);
    return _items.values.where((n) => n.at.isAfter(now) && n.at.isBefore(until)).toList()
      ..sort((a, b) => a.at.compareTo(b.at));
  }

  @override
  Future<void> init(void Function(String? payload, String? action) onSelect) => _inner.init(onSelect);

  @override
  Future<PermissionResult> requestPermission() => _inner.requestPermission();

  @override
  Future<void> schedule(LocalNotice notice) async {
    if (notice.at.isAfter(DateTime.now())) await _record(notice);
    await _inner.schedule(notice);
  }

  @override
  Future<void> show(LocalNotice notice) async {
    await _record(
      LocalNotice(
        id: notice.id,
        at: DateTime.now(),
        title: notice.title,
        body: notice.body,
        channel: notice.channel,
        payload: notice.payload,
        countdownTo: notice.countdownTo,
      ),
    );
    await _inner.show(notice);
  }

  @override
  Future<bool?> enabled() => _inner.enabled();

  @override
  Future<void> cancel(int id) async {
    await _forget((n) => n == id);
    await _inner.cancel(id);
  }

  @override
  Future<void> cancelRange(int from, int to) async {
    await _forget((n) => n >= from && n <= to);
    await _inner.cancelRange(from, to);
  }
}
