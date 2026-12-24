import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/data/saved_audio.dart';

import '../support/memory_db.dart';

void main() {
  test('starts empty and survives bad stored values', () {
    expect(SavedAudio.decode(null).surahs('minshawi'), isEmpty);
    expect(SavedAudio.decode('not json').surahs('minshawi'), isEmpty);
    expect(SavedAudio.decode('{"minshawi": "1"}').surahs('minshawi'), isEmpty);
  });

  test('tracks surahs per reciter', () {
    final saved = const SavedAudio(
      {},
    ).toggled('minshawi', 18, saved: true).toggled('minshawi', 1, saved: true).toggled('husary', 36, saved: true);
    expect(saved.has('minshawi', 18), isTrue);
    expect(saved.has('husary', 18), isFalse);
    expect(saved.toggled('minshawi', 18, saved: false).has('minshawi', 18), isFalse);
  });

  test('round-trips through the settings store', () async {
    final store = AppStore(MemoryDb());
    await const SavedAudio({}).toggled('minshawi', 67, saved: true).toggled('minshawi', 1, saved: true).write(store);
    final back = await SavedAudio.read(store);
    expect(back.surahs('minshawi'), {1, 67});
    expect(await store.setting(SavedAudio.settingKey), '{"minshawi":[1,67]}');
  });

  test('drops reciters with nothing saved', () {
    final saved = const SavedAudio({}).toggled('ajamy', 2, saved: true).toggled('ajamy', 2, saved: false);
    expect(saved.encode(), '{}');
  });
}
