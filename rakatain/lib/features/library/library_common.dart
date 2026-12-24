import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/guide.dart';
import 'package:rakatain/core/content/library_content.dart';
import 'package:rakatain/core/platform/recitation_library.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';

final libraryProvider = FutureProvider<LibraryContent>((ref) => LibraryContent.load(ref.read(assetBundleProvider)));

final guideProvider = FutureProvider<AppGuide>((ref) => AppGuide.load(ref.read(assetBundleProvider)));

final recitationLibraryProvider = FutureProvider<RecitationLibrary>((ref) async {
  final root = await ref.read(externalServiceProvider).supportPath('recitations');
  return RecitationLibrary(root: root);
});

const topicIcons = <String, IconData>{
  'feather': Ic.feather,
  'heart': Ic.heart,
  'rotateCw': Ic.rotateCw,
  'shieldCheck': Ic.shieldCheck,
  'sunMedium': Ic.sunMedium,
  'trendingUp': Ic.trendingUp,
  'graduationCap': Ic.graduationCap,
  'flag': Ic.flag,
  'userRound': Ic.userRound,
  'star': Ic.star,
  'zap': Ic.zap,
  'hourglass': Ic.hourglass,
  'house': Ic.house,
  'users': Ic.users,
  'heartHandshake': Ic.heartHandshake,
  'handHeart': Ic.handHeart,
  'smartphone': Ic.smartphone,
  'clock': Ic.clock,
  'sparkles': Ic.sparkles,
  'sprout': Ic.sprout,
};

/// Shows a spinner while the library loads and a quiet note if it fails.
class LibraryGate extends ConsumerWidget {
  const LibraryGate({required this.title, required this.builder, super.key});

  final String title;
  final List<Widget> Function(LibraryContent library) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    return AppScreen(
      title: title,
      children: switch (library) {
        AsyncData(:final value) => builder(value),
        AsyncError() => [EmptyNote(context.l.libraryFailed, icon: Ic.triangleAlert)],
        _ => [
          SizedBox(
            height: 60.u,
            child: const Center(child: CircularProgressIndicator()),
          ),
        ],
      },
    );
  }
}
