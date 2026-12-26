import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:rakatain/core/data/app_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Where Rafiq's answers come from. The web app calls its own host, so a
/// deployment answers from itself; the phone apps call the published site.
const rafiqAgentUrl = String.fromEnvironment(
  'RAFIQ_URL',
  defaultValue: 'https://rakatain-website.vercel.app/api/rafiq',
);

/// A copy of the site without the API (such as GitHub Pages) asks the main one.
Uri rafiqEndpoint() =>
    kIsWeb && Uri.base.host.endsWith('vercel.app') ? Uri.base.resolve('api/rafiq') : Uri.parse(rafiqAgentUrl);

/// The session token, when there is one. A signed-out reader is known by the
/// device id instead, so this may be null without closing the model.
String? rafiqAccessToken() {
  try {
    return Supabase.instance.client.auth.currentSession?.accessToken;
  } on Object {
    return null;
  }
}

/// The id this install is known by when nobody is signed in: made once,
/// stored on the device, never shown to the reader. The endpoint hashes it
/// again before it reaches the database.
Future<String> rafiqDeviceId(AppStore store) async {
  final saved = await store.setting('rafiq_device');
  if (saved != null && saved.length >= 16) return saved;
  final random = Random.secure();
  final made = [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  await store.setSetting('rafiq_device', made);
  return made;
}

/// Lines the model writes for the app (ACTION:, AYAH:) are never shown while
/// an answer streams in; the finished answer has them parsed out already.
String withoutMarkers(String text) => text
    .split('\n')
    .where((line) => !RegExp(r'^\s*(?:ACTION|ROUTE|AYAH|CHOICES)\s*:', caseSensitive: false).hasMatch(line))
    .join('\n');

/// One answer from the model: text, verses to show from the bundled mushaf,
/// an in-app route, and the pages the answer was grounded on.
class RafiqAnswer {
  const RafiqAnswer(
    this.reply,
    this.verses,
    this.routes,
    this.sources, {
    this.model = '',
    this.cached = false,
    this.choices = const [],
  });

  factory RafiqAnswer.fromJson(Map<String, dynamic> json) => RafiqAnswer(
    json['reply'] as String? ?? '',
    [for (final v in (json['verses'] as List? ?? const []).cast<List<dynamic>>()) (v[0] as int, v[1] as int)],
    [
      ...(json['actions'] as List? ?? const []).cast<String>(),
      if (json['actions'] == null && json['route'] is String) json['route'] as String,
    ],
    [
      for (final s in (json['sources'] as List? ?? const []).cast<Map<String, dynamic>>())
        (s['title'] as String, s['url'] as String),
    ],
    model: json['model'] as String? ?? '',
    cached: json['cached'] == true,
    choices: (json['choices'] as List? ?? const []).whereType<String>().toList(),
  );

  /// Short answers to a question the model asked back, offered to tap.
  final List<String> choices;

  final String reply;
  final List<(int, int)> verses;

  /// Screens that help act on the answer, offered as buttons and never opened
  /// on their own.
  final List<String> routes;
  final List<(String, String)> sources;
  final String model;
  final bool cached;
}

/// What arrives while an answer is being written.
sealed class RafiqEvent {
  const RafiqEvent();
}

/// More text for the bubble being written.
class RafiqDelta extends RafiqEvent {
  const RafiqDelta(this.text);
  final String text;
}

/// Start the bubble again: the attempt that was streaming was thrown away.
class RafiqReset extends RafiqEvent {
  const RafiqReset();
}

class RafiqDone extends RafiqEvent {
  const RafiqDone(this.answer);
  final RafiqAnswer answer;
}

class RafiqFailure extends RafiqEvent {
  const RafiqFailure(this.reason);
  final String reason;
}

/// The client stops waiting long before the old 32 seconds: the server answers
/// in two attempts of a few seconds each, and anything slower is answered on the
/// device instead.
const _firstByte = Duration(seconds: 9);
const _idle = Duration(seconds: 10);
const _total = Duration(seconds: 15);

/// Asks Rafiq, yielding the answer as it is written. The stream always ends
/// with either [RafiqDone] or [RafiqFailure]; a caller that gets neither has
/// been cancelled.
Stream<RafiqEvent> askRafiq({
  required String text,
  required List<Map<String, Object?>> history,
  required List<Map<String, String>> map,
  required String me,
  required String device,
  String? token,

  /// A tale a child just heard, for a question about it: title, lines and
  /// sources. The answer then stays inside the tale.
  Map<String, Object?>? tale,
}) async* {
  final client = http.Client();
  Timer? watchdog;
  try {
    final request = http.Request('POST', rafiqEndpoint())
      ..headers.addAll({
        'content-type': 'application/json',
        'accept': 'text/event-stream',
        'x-rafiq-device': device,
        if (token != null && token.isNotEmpty) 'authorization': 'Bearer $token',
      })
      ..body = jsonEncode({'text': text, 'history': history, 'map': map, 'me': me, 'tale': ?tale});

    final http.StreamedResponse response;
    try {
      response = await client.send(request).timeout(_firstByte);
    } on Object catch (error) {
      yield RafiqFailure('$error');
      return;
    }

    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      yield RafiqFailure('${response.statusCode} ${body.length > 220 ? body.substring(0, 220) : body}');
      return;
    }

    watchdog = Timer(_total, client.close);

    // A server that answers in one piece (an older deployment, or a cached
    // answer written as JSON) is read the way it was before.
    final type = response.headers['content-type'] ?? '';
    if (!type.contains('text/event-stream')) {
      final body = await response.stream.bytesToString();
      try {
        final json = jsonDecode(body);
        if (json is Map<String, dynamic>) {
          yield RafiqDone(RafiqAnswer.fromJson(json));
          return;
        }
      } on FormatException {
        // Falls through to the failure below.
      }
      yield const RafiqFailure('shape');
      return;
    }

    var buffer = '';
    await for (final chunk in response.stream.transform(utf8.decoder).timeout(_idle)) {
      buffer += chunk;
      var cut = buffer.indexOf('\n\n');
      while (cut >= 0) {
        final frame = buffer.substring(0, cut);
        buffer = buffer.substring(cut + 2);
        final event = _read(frame);
        if (event != null) yield event;
        cut = buffer.indexOf('\n\n');
      }
    }
  } on Object catch (error) {
    yield RafiqFailure('$error');
  } finally {
    watchdog?.cancel();
    client.close();
  }
}

/// One server-sent event: an `event:` name and one line of JSON.
RafiqEvent? _read(String frame) {
  String? name;
  final data = StringBuffer();
  for (final line in frame.split('\n')) {
    if (line.startsWith('event:')) {
      name = line.substring(6).trim();
    } else if (line.startsWith('data:')) {
      data.write(line.substring(5).trimLeft());
    }
  }
  if (data.isEmpty) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(data.toString());
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  switch (name) {
    case 'delta':
      final text = decoded['text'];
      return text is String && text.isNotEmpty ? RafiqDelta(text) : null;
    case 'reset':
      return const RafiqReset();
    case 'done':
      return RafiqDone(RafiqAnswer.fromJson(decoded));
    case 'error':
      return RafiqFailure('${decoded['reason'] ?? decoded['error'] ?? 'busy'}');
    default:
      return null;
  }
}
