import 'dart:convert';

import 'package:rakatain/core/data/app_store.dart';

/// Which surahs are kept on the device for each reciter. Playback reads this
/// once instead of asking storage about every verse.
class SavedAudio {
  const SavedAudio(this._byReciter);

  factory SavedAudio.decode(String? raw) {
    if (raw == null) return const SavedAudio({});
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return SavedAudio({
        for (final MapEntry(:key, :value) in json.entries) key: {for (final s in value as List) s as int},
      });
    } on FormatException {
      return const SavedAudio({});
    } on TypeError {
      return const SavedAudio({});
    }
  }

  static const settingKey = 'offline_audio';

  final Map<String, Set<int>> _byReciter;

  Set<int> surahs(String reciter) => _byReciter[reciter] ?? const {};

  bool has(String reciter, int surah) => surahs(reciter).contains(surah);

  SavedAudio toggled(String reciter, int surah, {required bool saved}) {
    final next = {...surahs(reciter)};
    saved ? next.add(surah) : next.remove(surah);
    return SavedAudio({..._byReciter, reciter: next});
  }

  String encode() => jsonEncode({
    for (final MapEntry(:key, :value) in _byReciter.entries)
      if (value.isNotEmpty) key: (value.toList()..sort()),
  });

  static Future<SavedAudio> read(AppStore store) async => SavedAudio.decode(await store.setting(settingKey));

  Future<void> write(AppStore store) => store.setSetting(settingKey, encode());
}
