import 'package:go_router/go_router.dart';
import 'package:rakatain/core/ui/ui.dart';

class MainShell extends StatelessWidget {
  const MainShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Ic.house, context.l.tabHome),
      (Ic.bookOpen, context.l.tabQuran),
      (Ic.sprout, context.l.tabHabit),
      (Ic.sparkles, context.l.tabWorship),
      (Ic.layoutGrid, context.l.tabMore),
    ];
    return Scaffold(
      body: AnimatedSwitcher(
        duration: Motion.medium,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: KeyedSubtree(key: ValueKey(shell.currentIndex), child: shell),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: isNight(context) ? AppColors.nightSurface : context.tone.surface,
          border: Border(top: BorderSide(color: isNight(context) ? AppColors.nightLine : context.tone.line)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 41.u,
            child: Row(
              children: [
                // Home sits in the middle, the way a hand rests on a phone.
                for (final i in const [1, 2, 0, 3, 4])
                  Expanded(
                    child: TourAnchor(
                      id: 'tab$i',
                      child: _TabItem(
                        icon: items[i].$1,
                        label: items[i].$2,
                        selected: i == shell.currentIndex,
                        center: i == 0,
                        onTap: () => shell.goBranch(i, initialLocation: i == shell.currentIndex),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.center = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool center;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? (isNight(context) ? AppColors.nightInk : context.tone.pine) : context.tone.muted;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedScale(
            duration: Motion.fast,
            scale: selected ? 1.08 : 1,
            child: center
                ? AnimatedOpacity(
                    duration: Motion.fast,
                    opacity: selected ? 1 : 0.85,
                    child: FeatureArt(icon, size: 10.5),
                  )
                : Icon(icon, size: 15.u, color: color),
          ),
          SizedBox(height: 1.u),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(fontSize: 8.u, color: color, fontWeight: selected ? FontWeight.w600 : FontWeight.w400),
          ),
        ],
      ),
    );
  }
}
