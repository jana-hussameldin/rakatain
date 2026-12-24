/// Reciters and their CDN editions. Rights for each reciter must be confirmed
/// before release; the list is the single place to add or remove one.
class Reciter {
  const Reciter(this.id, this.edition, this.bitrate, this.region, this.teacher);
  final String id;
  final String edition;
  final int bitrate;
  final String region;
  final bool teacher;

  String urlFor(int absoluteAyah) => 'https://cdn.islamic.network/quran/audio/$bitrate/$edition/$absoluteAyah.mp3';
}

const reciters = [
  Reciter('minshawi', 'ar.minshawi', 128, 'egypt', false),
  Reciter('husary', 'ar.husary', 128, 'egypt', true),
  Reciter('abdulbasit', 'ar.abdulbasitmurattal', 192, 'egypt', false),
  Reciter('alafasy', 'ar.alafasy', 128, 'gulf', false),
  Reciter('sudais', 'ar.abdurrahmaansudais', 192, 'haramain', false),
  Reciter('shuraim', 'ar.saoodshuraym', 128, 'haramain', false),
  Reciter('hudhaify', 'ar.hudhaify', 128, 'haramain', false),
  Reciter('ajamy', 'ar.ahmedajamy', 128, 'gulf', false),
  Reciter('ayyub', 'ar.muhammadayyoub', 128, 'haramain', false),
  Reciter('jibreel', 'ar.muhammadjibreel', 128, 'egypt', false),
];

Reciter reciterById(String? id) => reciters.firstWhere((r) => r.id == id, orElse: () => reciters.first);
