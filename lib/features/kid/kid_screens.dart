import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/domain/recitation.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/kid/kid_learn.dart';
import 'package:rakatain/features/kid/kid_play.dart';
import 'package:rakatain/features/quran/quran_common.dart';

const _skins = ['light', 'medium', 'tan', 'deep'];
const _hairs = ['black', 'brown', 'auburn'];
const _outfits = ['teal', 'sun', 'plum'];
const _skinColors = [Color(0xFFF9D7B9), Color(0xFFE8B58C), Color(0xFFC98F63), Color(0xFF8F5E3C)];
const _hairColors = [Color(0xFF2C2230), Color(0xFF5A3A28), Color(0xFF8A4B2A)];
const _outfitColors = [Color(0xFF3FA7A0), Color(0xFFE9A23B), Color(0xFFB48AD6)];

String defaultAvatar(String gender) => '${gender == 'f' ? 'girl' : 'boy'}_light_black_teal';

class KidAvatar extends StatelessWidget {
  const KidAvatar(this.id, {this.size = 60, super.key});

  final String? id;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/characters/${id ?? 'boy_light_black_teal'}.svg',
    height: size.u,
    excludeFromSemantics: true,
  );
}

class FanousArt extends StatelessWidget {
  const FanousArt({this.size = 60, super.key});

  final double size;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset('assets/characters/fanous.svg', height: size.u, excludeFromSemantics: true);
}

/// Screen 5. A pseudonym and birth year only, and never without guardian consent.
class AddChildScreen extends ConsumerStatefulWidget {
  const AddChildScreen({this.after, super.key});

  final String? after;

  @override
  ConsumerState<AddChildScreen> createState() => _AddChildScreenState();
}

class _AddChildScreenState extends ConsumerState<AddChildScreen> {
  final _name = TextEditingController();
  String _gender = 'm';
  int _age = 7;
  bool _letters = true;
  final Set<String> _memorized = {};
  bool _consent = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = ref.read(storeProvider);
    final id = await store.saveChild(
      name: _name.text.trim(),
      gender: _gender,
      age: _age,
      knowsLetters: _letters,
      memorized: _memorized.toList(),
      avatar: defaultAvatar(_gender),
    );
    await store.setSetting('consent_child_$id', '${store.now.toIso8601String()}|v1');
    if (mounted) context.pushReplacement('/child/$id/avatar?after=${widget.after ?? 'who'}');
  }

  @override
  Widget build(BuildContext context) {
    final surahs = [context.l.sFatiha, context.l.sIkhlas, context.l.sFalaq, context.l.sNas, context.l.sOther];
    final ready = _consent && _name.text.trim().isNotEmpty;
    return AppScreen(
      title: context.l.addChild,
      rafiq: false,
      // Consent sits with the button so it is never hidden below the fold.
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OptionTile(
            context.l.guardianConsent,
            multi: true,
            selected: _consent,
            onTap: () => setState(() => _consent = !_consent),
          ),
          SizedBox(height: 5.u),
          AppButton(context.l.allDone, onTap: ready ? _save : null),
        ],
      ),
      children: [
        TextField(
          controller: _name,
          maxLength: 20,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.childName, counterText: ''),
        ),
        Wrap(
          spacing: 6.u,
          runSpacing: 6.u,
          children: [
            Pill(context.l.boy, size: 11, selected: _gender == 'm', onTap: () => setState(() => _gender = 'm')),
            Pill(context.l.girl, size: 11, selected: _gender == 'f', onTap: () => setState(() => _gender = 'f')),
          ],
        ),
        SectionLabel(context.l.ageAsk),
        Wrap(
          spacing: 4.u,
          runSpacing: 6.u,
          children: [
            for (var a = 3; a <= 12; a++)
              Pill('$a', size: 11, selected: _age == a, onTap: () => setState(() => _age = a)),
          ],
        ),
        SectionLabel(context.l.lettersAsk),
        Wrap(
          spacing: 6.u,
          runSpacing: 6.u,
          children: [
            Pill(context.l.yes, size: 11, selected: _letters, onTap: () => setState(() => _letters = true)),
            Pill(context.l.notYet, size: 11, selected: !_letters, onTap: () => setState(() => _letters = false)),
          ],
        ),
        SectionLabel(context.l.memorizedAsk),
        Wrap(
          spacing: 4.u,
          runSpacing: 6.u,
          children: [
            for (final s in surahs)
              Pill(
                s,
                size: 10.5,
                selected: _memorized.contains(s),
                onTap: () => setState(() => _memorized.contains(s) ? _memorized.remove(s) : _memorized.add(s)),
              ),
          ],
        ),
      ],
    );
  }
}

class AvatarScreen extends ConsumerStatefulWidget {
  const AvatarScreen({required this.childId, this.after, super.key});

  final String childId;
  final String? after;

  @override
  ConsumerState<AvatarScreen> createState() => _AvatarScreenState();
}

class _AvatarScreenState extends ConsumerState<AvatarScreen> {
  String _kind = 'boy';
  int _skin = 0, _hair = 0, _outfit = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    ref.read(storeProvider).profiles().then((all) {
      final child = all.where((p) => p.id == widget.childId).firstOrNull;
      if (child != null && mounted) setState(() => _kind = child.isFemale ? 'girl' : 'boy');
    });
  }

  String get _id => '${_kind}_${_skins[_skin]}_${_hairs[_hair]}_${_outfits[_outfit]}';

  Widget _swatches(String label, List<Color> colors, int selected, ValueChanged<int> onTap) => Row(
    children: [
      SizedBox(width: 44.u, child: Muted(label, size: 10)),
      for (final (i, c) in colors.indexed)
        Padding(
          padding: EdgeInsetsDirectional.only(end: 6.u),
          child: Pressable(
            onTap: () => onTap(i),
            child: AnimatedContainer(
              duration: Motion.fast,
              width: 24.u,
              height: 24.u,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(width: 2.5, color: i == selected ? AppColors.kidPlum : Colors.transparent),
              ),
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.kidBackground,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(12.u),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _KidTitle(context.l.myLook),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6.u,
                runSpacing: 6.u,
                children: [
                  Pill(context.l.boy, size: 11, selected: _kind == 'boy', onTap: () => setState(() => _kind = 'boy')),
                  Pill(
                    context.l.girl,
                    size: 11,
                    selected: _kind == 'girl',
                    onTap: () => setState(() => _kind = 'girl'),
                  ),
                ],
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  child: Center(key: ValueKey(_id), child: KidAvatar(_id, size: 120)),
                ),
              ),
              _swatches(context.l.skinLabel, _skinColors, _skin, (i) => setState(() => _skin = i)),
              SizedBox(height: 7.u),
              _swatches(context.l.headLabel, _hairColors, _hair, (i) => setState(() => _hair = i)),
              SizedBox(height: 7.u),
              _swatches(context.l.clothesLabel, _outfitColors, _outfit, (i) => setState(() => _outfit = i)),
              SizedBox(height: 12.u),
              KidButton(
                context.l.thatsMe,
                onTap: () async {
                  if (_saving) return;
                  _saving = true;
                  final store = ref.read(storeProvider);
                  await store.updateChild(widget.childId, avatar: _id);
                  if (!context.mounted) return;
                  final next = switch (widget.after) {
                    'intake' => '/intake',
                    'permissions' => '/permissions',
                    'parents' => '/parents',
                    _ => null,
                  };
                  if (next != null) {
                    context.pushReplacement(next);
                    return;
                  }
                  // A freshly made child goes straight into their own space.
                  await store.setSetting('active_profile', widget.childId);
                  if (context.mounted) context.go('/kid');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KidTitle extends StatelessWidget {
  const _KidTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: 4.u),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontFamily: AppFonts.kid, fontSize: 16.u, fontWeight: FontWeight.w800, color: AppColors.kidPlum),
    ),
  );
}

/// Screen 10.
class WhoScreen extends ConsumerWidget {
  const WhoScreen({super.key});

  Future<void> _enter(BuildContext context, WidgetRef ref, Profile p) async {
    await ref.read(storeProvider).setSetting('active_profile', p.id);
    if (context.mounted) context.go(p.isChild ? '/kid' : '/home');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(profilesProvider).valueOrNull ?? const <Profile>[];
    final now = DateTime.now();
    return AppScreen(
      title: context.l.whoTitle,
      rafiq: false,
      children: [
        for (final p in profiles)
          AppCard(
            onTap: () => _enter(context, ref, p),
            child: Row(
              children: [
                p.isChild
                    ? KidAvatar(p.avatar ?? defaultAvatar(p.gender ?? ''), size: 34)
                    : Avatar((p.name ?? '').isEmpty ? '·' : p.name!.characters.first, size: 30),
                SizedBox(width: 8.u),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Heading(p.isChild ? (p.name ?? '') : context.l.forMyself),
                      Muted(p.isChild ? context.l.ageYears(p.ageOn(now)) : (p.name ?? '')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        AppButton(context.l.addChild, icon: Ic.plus, tone: ButtonTone.soft, onTap: () => context.push('/child/add')),
      ],
    );
  }
}

final _kidProfileProvider = storeQuery((s, _) => s.activeProfile());
final _kidStarsProvider = FutureProvider.family<int, String>((ref, id) {
  ref.watch(revisionProvider);
  return ref.read(storeProvider).kidStars(id);
});
final _kidLogProvider = FutureProvider.family<List<DbRow>, String>((ref, id) {
  ref.watch(revisionProvider);
  return ref.read(storeProvider).kidProgress(id);
});

/// Shell of the child interface: four tabs and no way into adult screens except
/// the parents' gate. This surface makes no network calls except verse audio.
class KidShell extends ConsumerStatefulWidget {
  const KidShell({super.key});

  @override
  ConsumerState<KidShell> createState() => _KidShellState();
}

class _KidShellState extends ConsumerState<KidShell> {
  int _tab = 0;
  int _usedMinutes = 0;
  (int, int)? _focus;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _tick());
    _tick(counting: false);
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _tick({bool counting = true}) async {
    final store = ref.read(storeProvider);
    final profile = await store.activeProfile();
    if (profile == null) return;
    final key = 'kid_minutes_${profile.id}_${dateKey(store.now)}';
    final used = (int.tryParse(await store.setting(key) ?? '') ?? 0) + (counting ? 1 : 0);
    if (counting) await store.setSetting(key, '$used');
    if (mounted) setState(() => _usedMinutes = used);
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(_kidProfileProvider);
    final profile = active.valueOrNull;
    if (profile == null && active.isLoading) return const LoadingScreen();
    // Opened from a link or by Rafiq while an adult is active, or before any
    // child was added: the profiles list, never the adult shown as a child.
    if (profile == null || !profile.isChild) return const WhoScreen();
    final girl = profile.isFemale;
    final accent = girl ? AppColors.kidPink : AppColors.kidSun;
    final border = girl ? AppColors.kidPinkBorder : AppColors.kidBorder;
    if (_usedMinutes >= (profile.dailyLimit ?? 20)) {
      return Scaffold(
        backgroundColor: girl ? AppColors.kidGirlBackground : AppColors.kidBackground,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(14.u),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: FanousArt(size: 90)),
                SizedBox(height: 10.u),
                _KidText(context.l.kidEnough, size: 15, bold: true, center: true),
                SizedBox(height: 14.u),
                Center(
                  child: Pressable(
                    onTap: () => context.push('/parents/gate'),
                    child: Padding(padding: EdgeInsets.all(5.u), child: _KidText(context.l.forParents, size: 9)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final tabs = [
      (Ic.star, context.l.kidTabMission),
      (Ic.bookHeart, context.l.kidTabQuran),
      (Ic.moonStar, context.l.kidTabTales),
      (Ic.smile, context.l.kidTabPlay),
      (Ic.award, context.l.kidTabStars),
    ];
    return Scaffold(
      backgroundColor: girl ? AppColors.kidGirlBackground : AppColors.kidBackground,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: Motion.medium,
                switchInCurve: Motion.swapIn,
                switchOutCurve: Motion.swapOut,
                child: KeyedSubtree(
                  key: ValueKey(_tab),
                  child: switch (_tab) {
                    0 => _MissionTab(
                      profile: profile,
                      onQuran: (verse) => setState(() {
                        _tab = 1;
                        _focus = verse;
                      }),
                    ),
                    1 => _QuranTab(key: ValueKey(_focus), profile: profile, focus: _focus),
                    2 => _TalesTab(profile: profile),
                    3 => KidPlayTab(profile: profile),
                    _ => _StarsTab(profile: profile),
                  },
                ),
              ),
            ),
            // Always-visible way out for the parent, behind the parents' gate.
            PositionedDirectional(
              top: 6.u,
              end: 6.u,
              child: Pressable(
                onTap: () => context.push('/parents/gate'),
                child: Container(
                  padding: EdgeInsets.all(7.u),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), shape: BoxShape.circle),
                  child: Icon(Ic.lock, size: 14.u, color: AppColors.kidPlum),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: border, width: 2)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 46.u,
            child: Row(
              children: [
                for (final (i, (icon, label)) in tabs.indexed)
                  Expanded(
                    child: Pressable(
                      onTap: () => setState(() => _tab = i),
                      semanticLabel: label,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: Motion.fast,
                            width: 28.u,
                            height: 24.u,
                            decoration: BoxDecoration(
                              color: i == _tab ? accent : Colors.transparent,
                              borderRadius: BorderRadius.circular(9.u),
                            ),
                            child: Icon(icon, size: 15.u, color: i == _tab ? AppColors.kidPlum : AppColors.kidMuted),
                          ),
                          Text(
                            label,
                            style: TextStyle(
                              fontFamily: AppFonts.kid,
                              fontSize: 9.u,
                              fontWeight: FontWeight.w700,
                              color: i == _tab ? AppColors.kidPlum : AppColors.kidMuted,
                            ),
                          ),
                        ],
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

class _KidCard extends StatelessWidget {
  const _KidCard({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      width: double.infinity,
      padding: EdgeInsets.all(9.u),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.u),
        border: Border.all(color: AppColors.kidBorder, width: 2),
      ),
      child: child,
    ),
  );
}

class _KidText extends StatelessWidget {
  const _KidText(this.text, {this.size = 12, this.bold = false, this.center = false});
  final String text;
  final double size;
  final bool bold;
  final bool center;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: center ? TextAlign.center : null,
    style: TextStyle(
      fontFamily: AppFonts.kid,
      fontSize: size.u,
      height: 1.4,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      color: AppColors.kidPlum,
    ),
  );
}

class _KidList extends StatelessWidget {
  const _KidList({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.all(11.u),
    children: [
      for (final (i, c) in children.indexed)
        Padding(
          padding: EdgeInsets.only(bottom: 12.u),
          child: Reveal(index: i, child: c),
        ),
    ],
  );
}

class _MissionTab extends ConsumerWidget {
  const _MissionTab({required this.profile, required this.onQuran});
  final Profile profile;
  final void Function((int, int) verse) onQuran;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kid = ref.watch(contentProvider).kid;
    final missions = (kid['missions'] as List).cast<Json>();
    final m = missions[DateTime.now().difference(DateTime(2026)).inDays % missions.length];
    final stars = ref.watch(_kidStarsProvider(profile.id)).valueOrNull ?? 0;
    final log = ref.watch(_kidLogProvider(profile.id)).valueOrNull ?? const <DbRow>[];
    final today = dateKey(DateTime.now());
    final pending = log.where((r) => r['kind'] == 'parent_task' && r['ref'] == today).firstOrNull;
    final now = DateTime.now();
    final part = daypartOf(now);
    final sky = switch (part) {
      Daypart.dawn => Sky.dawn,
      Daypart.morning => Sky.morning,
      Daypart.noon => Sky.noon,
      Daypart.afternoon || Daypart.evening => Sky.evening,
      Daypart.night => Sky.night,
    };
    final name = profile.name ?? '';
    final greeting = now.hour < 12 ? context.l.kidGoodMorning(name) : context.l.kidGoodEvening(name);
    final done = _doneAyahs(log);
    final quran = ref.watch(contentProvider).quran;
    (int, int)? resume;
    for (final s in _kidSurahs) {
      for (var a = 1; a <= quran.surah(s).count && resume == null; a++) {
        if (!done.contains('$s:$a')) resume = (s, a);
      }
      if (resume != null) break;
    }
    return _KidList(
      children: [
        SkyBackdrop(
          image: sky,
          radius: 22,
          drift: true,
          child: Padding(
            padding: EdgeInsets.fromLTRB(11.u, 26.u, 11.u, 10.u),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                KidAvatar(profile.avatar ?? defaultAvatar(profile.gender ?? ''), size: 48),
                SizedBox(width: 7.u),
                Expanded(
                  child: Text(
                    greeting,
                    style: onSky(15, weight: FontWeight.w800).copyWith(fontFamily: AppFonts.kid),
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8.u, vertical: 4.u),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14.u)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Ic.star, size: 13.u, color: AppColors.kidSunShade),
                      SizedBox(width: 3.u),
                      _KidText(toArabicDigits(stars), bold: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const FanousArt(size: 44),
            SizedBox(width: 6.u),
            Expanded(child: _KidCard(child: _KidText(m['line'] as String, size: 11))),
          ],
        ),
        _KidCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _KidText(context.l.kidTodayMission, size: 10),
              _KidText(m['title'] as String, size: 14, bold: true),
              SizedBox(height: 6.u),
              KidButton(
                context.l.kidLetsGo,
                tone: profile.isFemale ? KidTone.pink : KidTone.sun,
                onTap: () => onQuran((m['s'] as int, m['a'] as int)),
              ),
            ],
          ),
        ),
        const KidValueTodayCard(),
        const KidReviewCard(),
        _KidCard(
          onTap: resume == null ? null : () => onQuran(resume!),
          child: Row(
            children: [
              Container(
                width: 40.u,
                height: 40.u,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AppColors.kidSky, shape: BoxShape.circle),
                child: Icon(Ic.bookHeart, size: 18.u, color: AppColors.kidPlum),
              ),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _KidText(context.l.kidJourneyTitle, size: 10),
                    _KidText(context.l.kidAyahsSaid(toArabicDigits(done.length)), size: 13, bold: true),
                    if (resume != null)
                      _KidText(
                        context.l.kidContinueAt(quran.surah(resume.$1).name, toArabicDigits(resume.$2)),
                        size: 9.5,
                      ),
                  ],
                ),
              ),
              Icon(Ic.chevronLeft, size: 15.u, color: AppColors.kidMuted),
            ],
          ),
        ),
        _KidCard(
          onTap: pending != null
              ? null
              : () => ref.read(storeProvider).addKidStars(profile.id, 'parent_task', today, state: 'pending'),
          child: Row(
            children: [
              Icon(
                pending == null ? Ic.heartHandshake : (pending['state'] == 'done' ? Ic.circleCheck : Ic.clock),
                size: 15.u,
                color: AppColors.kidPlum,
              ),
              SizedBox(width: 6.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _KidText(context.l.kidWithParent, size: 10),
                    _KidText(m['parent'] as String, size: 11, bold: true),
                    if (pending != null && pending['state'] == 'pending') _KidText(context.l.kidWaitParent, size: 9),
                  ],
                ),
              ),
            ],
          ),
        ),
        Center(
          child: Pressable(
            onTap: () => context.push('/parents/gate'),
            child: Padding(padding: EdgeInsets.all(5.u), child: _KidText(context.l.forParents, size: 9)),
          ),
        ),
      ],
    );
  }
}

/// The surahs a child learns, in the order taught: al-Fatiha, then the last
/// three parts of the Quran from the shortest surah back to al-Mujadila.
final _kidSurahs = [1, for (var s = 114; s >= 58; s--) s];

/// Verses the child has said three times, as "surah:ayah".
Set<String> _doneAyahs(List<DbRow> log) => {
  for (final r in log)
    if (r['kind'] == 'mission' && r['state'] == 'done' && r['ref'] != null) r['ref']! as String,
};

class _QuranTab extends ConsumerStatefulWidget {
  const _QuranTab({required this.profile, this.focus, super.key});
  final Profile profile;

  /// Opens straight on this verse, from the mission card.
  final (int, int)? focus;

  @override
  ConsumerState<_QuranTab> createState() => _QuranTabState();
}

class _QuranTabState extends ConsumerState<_QuranTab> {
  int? _surah;
  int _ayah = 1;
  int _repeat = 0;
  int? _picked;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    if (widget.focus case (final s, final a)) {
      _surah = s;
      _ayah = a;
    }
  }

  @override
  void dispose() {
    if (_listening) unawaited(ref.read(speechServiceProvider).stop());
    super.dispose();
  }

  /// Listens to the child say the ayah and counts it once most words match.
  /// Where the browser has no speech recognition, a tap counts as saying it.
  Future<void> _say(int s, int a, bool saidBefore) async {
    final speech = ref.read(speechServiceProvider);
    if (_listening) {
      await speech.stop();
      return;
    }
    if (!await speech.available()) return _counted(s, a, saidBefore);
    if (!mounted) return;
    setState(() => _listening = true);
    final words = ref.read(contentProvider).quran.ayah(s, a).split(' ');
    await speech.listen(
      maxDuration: const Duration(seconds: 25),
      onResult: (heard, done) {
        if (!done || !mounted) return;
        setState(() => _listening = false);
        if (heard.isEmpty) return noteSpeechMiss(context, speech.lastMiss);
        final states = alignRecitation(words, heard);
        final right = states.where((w) => w == WordState.correct).length;
        if (right >= (words.length * 0.7).ceil()) {
          showNote(context, context.l.kidSayGood);
          unawaited(_counted(s, a, saidBefore));
        } else {
          showNote(context, context.l.kidSayAgain);
        }
      },
    );
  }

  Future<void> _counted(int s, int a, bool saidBefore) async {
    final count = (_repeat + 1).clamp(0, 3);
    setState(() => _repeat = count);
    if (count == 3 && !saidBefore) {
      await ref.read(storeProvider).addKidStars(widget.profile.id, 'mission', '$s:$a');
      if (mounted) showNote(context, context.l.kidStarWon);
    }
  }

  void _open(int surah, int ayah) => setState(() {
    _surah = surah;
    _ayah = ayah;
    _repeat = 0;
    _picked = null;
  });

  @override
  Widget build(BuildContext context) {
    final log = ref.watch(_kidLogProvider(widget.profile.id)).valueOrNull ?? const <DbRow>[];
    final done = _doneAyahs(log);
    final surah = _surah;
    return surah == null ? _journey(done) : _practice(surah, done);
  }

  Widget _journey(Set<String> done) {
    final quran = ref.watch(contentProvider).quran;
    final girl = widget.profile.isFemale;
    return _KidList(
      children: [
        _KidTitle(context.l.kidJourneyTitle),
        _KidText(context.l.kidJourneySub, size: 10.5, center: true),
        for (final (i, number) in _kidSurahs.indexed)
          Builder(
            builder: (context) {
              final info = quran.surah(number);
              final said = [
                for (var a = 1; a <= info.count; a++)
                  if (done.contains('$number:$a')) a,
              ];
              final complete = said.length == info.count;
              final next = complete
                  ? 1
                  : [for (var a = 1; a <= info.count; a++) a].firstWhere((a) => !said.contains(a));
              final color = complete
                  ? AppColors.kidLeaf
                  : (said.isEmpty ? Colors.white : (girl ? AppColors.kidPink : AppColors.kidSun));
              return Padding(
                // A gentle zigzag so the list reads as a path to walk.
                padding: EdgeInsetsDirectional.only(start: i.isEven ? 0 : 26.u, end: i.isEven ? 26.u : 0),
                child: _KidCard(
                  onTap: () => _open(number, next),
                  child: Row(
                    children: [
                      Container(
                        width: 34.u,
                        height: 34.u,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.kidBorder, width: 2),
                        ),
                        child: complete
                            ? Icon(Ic.check, size: 16.u, color: Colors.white)
                            : _KidText(toArabicDigits(i + 1), size: 13, bold: true),
                      ),
                      SizedBox(width: 8.u),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _KidText(info.name, size: 14, bold: true),
                            _KidText(
                              complete
                                  ? context.l.kidSurahDone
                                  : context.l.kidAyahsOf(toArabicDigits(said.length), toArabicDigits(info.count)),
                              size: 9.5,
                            ),
                          ],
                        ),
                      ),
                      _StarRow(filled: info.count == 0 ? 0 : (3 * said.length / info.count).floor()),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _practice(int s, Set<String> done) {
    final content = ref.watch(contentProvider);
    final quran = content.quran;
    final info = quran.surah(s);
    final a = _ayah.clamp(1, info.count);
    final words = quran.ayah(s, a).split(' ');
    final next = words.last;
    // Two real mushaf words, never the same one twice.
    final nas = quran.ayah(114, 2).split(' ').last;
    final decoy = nas == next ? quran.ayah(113, 1).split(' ').last : nas;
    final options = [next, decoy]..sort();
    final saidBefore = done.contains('$s:$a');
    final tone = widget.profile.isFemale ? KidTone.pink : KidTone.sun;
    return _KidList(
      children: [
        Row(
          children: [
            Pressable(
              onTap: () => setState(() => _surah = null),
              semanticLabel: context.l.kidAllSurahs,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 9.u, vertical: 5.u),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14.u),
                  border: Border.all(color: AppColors.kidBorder, width: 2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Ic.chevronRight, size: 13.u, color: AppColors.kidPlum),
                    _KidText(context.l.kidAllSurahs, size: 10, bold: true),
                  ],
                ),
              ),
            ),
            Expanded(child: _KidTitle(info.name)),
            SizedBox(width: 40.u),
          ],
        ),
        ProgressBar(a / info.count, height: 7),
        _KidText(context.l.kidAyahNumber(toArabicDigits(a), toArabicDigits(info.count)), size: 10, center: true),
        _KidCard(
          child: Text(
            quran.slice(s, a, 0, null, mark: true),
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: TextStyle(fontFamily: AppFonts.quran, fontSize: 18.u, height: 2.1, color: AppColors.kidPlum),
          ),
        ),
        KidAyahMeaning(surah: s, ayah: a),
        _KidText(saidBefore ? context.l.kidSaidBefore : context.l.kidHearThenSay, center: true),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [for (var i = 0; i < 3; i++) _Dot(on: i < _repeat || saidBefore)],
        ),
        Row(
          children: [
            Expanded(
              child: KidButton(
                context.l.listen,
                icon: Ic.volume2,
                tone: KidTone.sky,
                onTap: () => ref.read(quranAudioProvider).playAyah(context, s, a),
              ),
            ),
            SizedBox(width: 6.u),
            Expanded(
              child: KidButton(
                _listening ? context.l.kidListening : context.l.kidSay,
                icon: _listening ? Ic.square : Ic.mic,
                tone: _listening ? KidTone.coral : KidTone.leaf,
                onTap: () => _say(s, a, saidBefore),
              ),
            ),
          ],
        ),
        if (words.length > 1)
          _KidCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _KidText(context.l.kidNextWord, bold: true, center: true),
                Text(
                  words.sublist(0, words.length - 1).join(' '),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontFamily: AppFonts.quran, fontSize: 15.u, height: 2, color: AppColors.kidPlum),
                ),
                for (final (i, o) in options.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: 5.u),
                    child: KidButton(
                      o,
                      quran: true,
                      tone: _picked == i ? (o == next ? KidTone.leaf : KidTone.coral) : KidTone.sky,
                      onTap: () => setState(() => _picked = i),
                    ),
                  ),
                if (_picked != null)
                  Padding(
                    padding: EdgeInsets.only(top: 5.u),
                    child: _KidText(
                      options[_picked!] == next ? context.l.kidWellDone : context.l.kidTryAgain,
                      bold: true,
                      center: true,
                    ),
                  ),
              ],
            ),
          ),
        Row(
          children: [
            if (a > 1)
              Expanded(
                child: KidButton(context.l.kidPrevAyah, tone: KidTone.sky, onTap: () => _open(s, a - 1)),
              ),
            if (a > 1 && a < info.count) SizedBox(width: 6.u),
            if (a < info.count)
              Expanded(
                child: KidButton(context.l.kidNextAyah, tone: tone, onTap: () => _open(s, a + 1)),
              ),
            if (a == info.count)
              Expanded(
                child: KidButton(context.l.kidAllSurahs, tone: tone, onTap: () => setState(() => _surah = null)),
              ),
          ],
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: Motion.medium,
    curve: Curves.easeOutBack,
    width: 16.u,
    height: 16.u,
    margin: EdgeInsets.symmetric(horizontal: 4.u),
    decoration: BoxDecoration(
      color: on ? AppColors.kidLeaf : Colors.white,
      shape: BoxShape.circle,
      border: Border.all(color: on ? AppColors.kidLeafShade : AppColors.kidBorder, width: 2),
    ),
  );
}

class _StarRow extends StatelessWidget {
  const _StarRow({required this.filled});
  final int filled;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        Icon(Ic.star, size: 12.u, color: i < filled ? AppColors.kidSunShade : AppColors.kidBorder),
    ],
  );
}

class _TalesTab extends ConsumerStatefulWidget {
  const _TalesTab({required this.profile});
  final Profile profile;

  @override
  ConsumerState<_TalesTab> createState() => _TalesTabState();
}

class _TalesTabState extends ConsumerState<_TalesTab> {
  int _cat = 0;
  Json? _open;
  String? _hero;

  @override
  Widget build(BuildContext context) {
    const cats = ['animals', 'prophets', 'women', 'heroes', 'quran'];
    if (_cat == 3) return _heroes(context);
    final tales = ref.watch(kidTalesRawProvider).valueOrNull ?? const <String, Json>{};
    // Stories from the shelf that have a told version, then tales told only
    // for children, such as the women companions.
    final stories = <Json>[
      for (final s in ref.watch(contentProvider).stories)
        if (s['cat'] == cats[_cat] && tales.containsKey(s['key'])) s,
      for (final MapEntry(:key, :value) in tales.entries)
        if (value['cat'] == cats[_cat]) {'key': key, 'title': value['title']},
    ];
    final narrated = ref.watch(kidNarratedProvider).valueOrNull ?? const <String>{};
    bool heard(Json story) => narrated.contains(tales[story['key']]?['audio'] ?? story['key']);
    if (_open != null) {
      return _KidList(
        children: [
          _KidTitle(_open!['title'] as String),
          KidTaleExtras(taleKey: _open!['key'] as String, profileId: widget.profile.id),
          // The tale's own verses and lesson are inside the extras above; one
          // button ends it and gives the star.
          KidButton(
            context.l.kidTaleFinished,
            icon: Ic.star,
            tone: KidTone.leaf,
            onTap: () async {
              await ref.read(storeProvider).addKidStars(widget.profile.id, 'tale', _open!['key'] as String);
              if (mounted) setState(() => _open = null);
            },
          ),
          _KidText(context.l.kidScreenOff, size: 9, center: true),
          KidButton(context.l.back, tone: KidTone.sky, onTap: () => setState(() => _open = null)),
        ],
      );
    }
    return _KidList(
      children: [
        _KidTitle(context.l.kidTabTales),
        Segmented(
          items: [
            context.l.catAnimals,
            context.l.catProphets,
            context.l.catWomen,
            context.l.kidCatHeroes,
            context.l.catQuranStories,
          ],
          selected: _cat,
          onChanged: (v) => setState(() => _cat = v),
        ),
        for (final (i, s) in stories.indexed)
          _KidCard(
            onTap: () => setState(() => _open = s),
            child: Row(
              children: [
                Container(
                  width: 40.u,
                  height: 40.u,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const [AppColors.kidSky, AppColors.kidLeaf, AppColors.kidSun, AppColors.kidPink][i % 4],
                    shape: BoxShape.circle,
                  ),
                  child: switch (tales[s['key']]?['art']) {
                    final String art => KidArt(art, size: 34),
                    _ => Icon(Ic.moonStar, size: 18.u, color: AppColors.kidPlum),
                  },
                ),
                SizedBox(width: 8.u),
                Expanded(child: _KidText(s['title'] as String, size: 13, bold: true)),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8.u, vertical: 3.u),
                  decoration: BoxDecoration(color: AppColors.kidBackground, borderRadius: BorderRadius.circular(12.u)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    // "Listen" only where a recorded narration exists.
                    children: [
                      Icon(heard(s) ? Ic.play : Ic.bookOpen, size: 11.u, color: AppColors.kidPlum),
                      SizedBox(width: 2.u),
                      _KidText(heard(s) ? context.l.listen : context.l.kidReadTale, size: 9.5, bold: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// The companions for a child: each one's picture, who they were and the
  /// lesson, with the whole sourced story to read together with a parent.
  Widget _heroes(BuildContext context) {
    final l = context.l;
    final tales = ref.watch(kidTalesRawProvider).valueOrNull ?? const <String, Json>{};
    final hero = _hero;
    if (hero != null && tales[hero] != null) {
      return _KidList(
        children: [
          _KidTitle(tales[hero]!['title'] as String),
          KidTaleExtras(taleKey: hero, profileId: widget.profile.id),
          KidButton(l.back, tone: KidTone.sky, onTap: () => setState(() => _hero = null)),
        ],
      );
    }
    final colors = const [AppColors.kidSky, AppColors.kidLeaf, AppColors.kidSun, AppColors.kidPink];
    Widget card(int i, String key, Json t) => _KidCard(
      onTap: () => setState(() => _hero = key),
      child: Row(
        children: [
          Container(
            width: 44.u,
            height: 44.u,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: colors[i % colors.length], shape: BoxShape.circle),
            child: KidArt(t['art'] as String, size: 30),
          ),
          SizedBox(width: 8.u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _KidText(t['title'] as String, size: 12.5, bold: true),
                _KidText(t['lesson'] as String, size: 9.5),
              ],
            ),
          ),
        ],
      ),
    );
    final heroes = [
      for (final e in tales.entries)
        if (e.value['cat'] == 'heroes') e,
    ];
    final battles = [
      for (final e in tales.entries)
        if (e.value['cat'] == 'battles') e,
    ];
    return _KidList(
      children: [
        _KidTitle(l.kidTabTales),
        Segmented(
          items: [l.catAnimals, l.catProphets, l.catWomen, l.kidCatHeroes, l.catQuranStories],
          selected: _cat,
          onChanged: (v) => setState(() => _cat = v),
        ),
        _KidText(l.kidHeroesIntro, size: 10, center: true),
        for (final (i, e) in heroes.indexed) card(i, e.key, e.value),
        if (battles.isNotEmpty) _KidText(l.kidBattlesTitle, size: 13, bold: true, center: true),
        for (final (i, e) in battles.indexed) card(i + 1, e.key, e.value),
      ],
    );
  }
}

/// Screens 45, 46. Stars reward effort and are never compared with anyone.
class _StarsTab extends ConsumerWidget {
  const _StarsTab({required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stars = ref.watch(_kidStarsProvider(profile.id)).valueOrNull ?? 0;
    final value = ref.watch(_kidValueProvider(profile.id)).valueOrNull;
    final habit = ref.watch(_kidHabitProvider).valueOrNull;
    final log = ref.watch(_kidLogProvider(profile.id)).valueOrNull ?? const <DbRow>[];
    final today = DateTime.now();
    final activeDays = {
      for (final r in log)
        if (r['state'] == 'done' && r['at'] is int) dateKey(DateTime.fromMillisecondsSinceEpoch(r['at']! as int)),
    };
    const milestones = [1, 5, 10, 25, 50, 100];
    return _KidList(
      children: [
        _KidTitle(context.l.kidTabStars),
        _KidCard(
          child: Column(
            children: [
              Icon(Ic.star, size: 34.u, color: AppColors.kidSun),
              // Zero is shown as words: the Arabic digit ٠ reads as a dot to a child.
              if (stars == 0)
                _KidText(context.l.kidNoStarsYet, size: 12, bold: true, center: true)
              else ...[
                _KidText(toArabicDigits(stars), size: 28, bold: true),
                _KidText(context.l.kidSkyGlows, size: 11),
                _KidText(context.l.kidEarned, size: 9),
              ],
            ],
          ),
        ),
        _KidCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _KidText(context.l.kidBadges, bold: true, center: true),
              SizedBox(height: 6.u),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10.u,
                runSpacing: 8.u,
                children: [
                  for (final m in milestones)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: Motion.medium,
                          width: 46.u,
                          height: 46.u,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: stars >= m ? AppColors.kidSun : AppColors.kidBackground,
                            border: Border.all(
                              color: stars >= m ? AppColors.kidSunShade : AppColors.kidBorder,
                              width: 2,
                            ),
                          ),
                          child: Icon(Ic.star, size: 20.u, color: stars >= m ? Colors.white : AppColors.kidBorder),
                        ),
                        SizedBox(height: 2.u),
                        _KidText(toArabicDigits(m), size: 10, bold: stars >= m),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
        _KidCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _KidText(context.l.kidThisWeek, bold: true, center: true),
              SizedBox(height: 6.u),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (var d = 6; d >= 0; d--)
                    Builder(
                      builder: (context) {
                        final day = today.subtract(Duration(days: d));
                        final on = activeDays.contains(dateKey(day));
                        return Column(
                          children: [
                            Container(
                              width: 26.u,
                              height: 26.u,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: on ? AppColors.kidLeaf : Colors.white,
                                border: Border.all(color: on ? AppColors.kidLeafShade : AppColors.kidBorder, width: 2),
                              ),
                              child: on ? Icon(Ic.check, size: 13.u, color: Colors.white) : null,
                            ),
                            SizedBox(height: 2.u),
                            _KidText(toArabicDigits(day.day), size: 8.5),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        if (value != null)
          _KidCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _KidText(context.l.kidMyTrait, size: 10, center: true),
                _KidText(value, bold: true, center: true),
              ],
            ),
          ),
        if (habit != null)
          _KidCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _KidText(habit.title, bold: true, center: true),
                SizedBox(height: 3.u),
                KidButton(
                  context.l.kidSaidIt,
                  tone: KidTone.leaf,
                  onTap: () async {
                    final store = ref.read(storeProvider);
                    await store.markHabit(habit.id, store.now, 'done');
                    await store.addKidStars(profile.id, 'habit', dateKey(store.now));
                  },
                ),
                _KidText(context.l.kidForgot, size: 9, center: true),
              ],
            ),
          ),
        _KidText(context.l.kidEnough, center: true),
      ],
    );
  }
}

final _kidValueProvider = FutureProvider.family<String?, String>((ref, id) {
  ref.watch(revisionProvider);
  return ref.read(storeProvider).setting('kid_value_$id');
});
final _kidHabitProvider = storeQuery((s, _) => s.activeHabit(kind: 'child'));
final _kidMinutesProvider = FutureProvider.family<int, String>((ref, id) async {
  ref.watch(revisionProvider);
  final store = ref.read(storeProvider);
  return int.tryParse(await store.setting('kid_minutes_${id}_${dateKey(store.now)}') ?? '') ?? 0;
});

/// Screen 47: an arithmetic check, then the parent's PIN.
class ParentGateScreen extends ConsumerStatefulWidget {
  const ParentGateScreen({super.key});

  @override
  ConsumerState<ParentGateScreen> createState() => _ParentGateScreenState();
}

class _ParentGateScreenState extends ConsumerState<ParentGateScreen> {
  late final int _a = 3 + DateTime.now().second % 6;
  late final int _b = 4 + DateTime.now().minute % 5;
  String _entry = '';
  bool _passedMath = false;
  String? _firstPin;

  Future<void> _digit(String d) async {
    final next = _entry + d;
    if (!_passedMath) {
      final expected = '${_a * _b}';
      if (next.length < expected.length) {
        setState(() => _entry = next);
      } else if (next == expected) {
        setState(() {
          _passedMath = true;
          _entry = '';
        });
      } else {
        setState(() => _entry = '');
      }
      return;
    }
    if (next.length < 4) {
      setState(() => _entry = next);
      return;
    }
    final store = ref.read(storeProvider);
    final adult = await store.adultProfile();
    final saved = adult?.pin;
    if (saved == null) {
      if (_firstPin == null) {
        setState(() {
          _firstPin = next;
          _entry = '';
        });
      } else if (_firstPin == next) {
        await store.setParentPin(next);
        if (mounted) context.pushReplacement('/parents');
      } else {
        setState(() {
          _firstPin = null;
          _entry = '';
        });
      }
    } else if (saved == next) {
      if (mounted) context.pushReplacement('/parents');
    } else {
      setState(() => _entry = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPin = ref.watch(adultProfileProvider).valueOrNull?.pin != null;
    final prompt = !_passedMath
        ? context.l.solveThis
        : (hasPin ? context.l.enterPin : (_firstPin == null ? context.l.createPin : context.l.repeatPin));
    return AppScreen(
      title: context.l.forParents,
      rafiq: false,
      children: [
        Heading(prompt, size: 12, center: true),
        if (!_passedMath)
          Text(
            '$_a × $_b = ${_entry.isEmpty ? '?' : _entry}',
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26.u, fontWeight: FontWeight.w700, color: AppColors.pine),
          )
        else
          Text(
            '•' * _entry.length,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26.u, color: AppColors.pine),
          ),
        SizedBox(height: 6.u),
        Directionality(
          textDirection: TextDirection.ltr,
          child: GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6.u,
            crossAxisSpacing: 6.u,
            childAspectRatio: 1.7,
            children: [
              for (final d in const ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', ''])
                d.isEmpty
                    ? const SizedBox.shrink()
                    : AppCard(
                        onTap: () => _digit(d),
                        padding: EdgeInsets.zero,
                        child: Center(
                          child: Text(
                            d,
                            style: TextStyle(fontSize: 16.u, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
            ],
          ),
        ),
        AppButton(context.l.backToKid, tone: ButtonTone.text, onTap: () => context.pop()),
      ],
    );
  }
}

/// Screen 48: scoped to this family's children on this phone.
class ParentDashboardScreen extends ConsumerStatefulWidget {
  const ParentDashboardScreen({super.key});

  @override
  ConsumerState<ParentDashboardScreen> createState() => _ParentDashboardScreenState();
}

class _ParentDashboardScreenState extends ConsumerState<ParentDashboardScreen> {
  String? _childId;

  @override
  Widget build(BuildContext context) {
    final children = (ref.watch(profilesProvider).valueOrNull ?? const <Profile>[]).where((p) => p.isChild).toList();
    if (children.isEmpty) {
      return AppScreen(
        title: context.l.parentDashboard,
        children: [
          EmptyNote(context.l.noChildren),
          AppButton(context.l.addChild, onTap: () => context.push('/child/add')),
        ],
      );
    }
    final child = children.firstWhere((c) => c.id == _childId, orElse: () => children.first);
    final log = ref.watch(_kidLogProvider(child.id)).valueOrNull ?? const <DbRow>[];
    final weekAgo = DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    final week = log.where((r) => (r['at']! as int) > weekAgo).toList();
    final tales = week.where((r) => r['kind'] == 'tale').length;
    final missions = week.where((r) => r['kind'] == 'mission').length;
    final pending = log.where((r) => r['kind'] == 'parent_task' && r['state'] == 'pending').toList();
    final store = ref.read(storeProvider);
    final quran = ref.watch(contentProvider).quran;
    final stars = ref.watch(_kidStarsProvider(child.id)).valueOrNull ?? 0;
    final said = _doneAyahs(log);
    final ayahs = said.length;
    final surahsDone = _kidSurahs.where((n) {
      final count = quran.surah(n).count;
      return [for (var a = 1; a <= count; a++) a].every((a) => said.contains('$n:$a'));
    }).length;
    final perDay = <String, int>{};
    for (final r in week) {
      if (r['state'] != 'done') continue;
      final day = dateKey(DateTime.fromMillisecondsSinceEpoch(r['at']! as int));
      perDay[day] = (perDay[day] ?? 0) + 1;
    }
    final minutesToday = ref.watch(_kidMinutesProvider(child.id)).valueOrNull ?? 0;
    return AppScreen(
      title: context.l.parentDashboard,
      trailing: BarIcon(
        Ic.house,
        label: context.l.tabHome,
        onTap: () async {
          final adult = await store.adultProfile();
          await store.setSetting('active_profile', adult?.id);
          if (context.mounted) context.go('/home');
        },
      ),
      children: [
        Segmented(
          items: [for (final c in children) context.l.nameAge(c.name ?? '', c.ageOn(DateTime.now()))],
          selected: children.indexOf(child),
          onChanged: (v) => setState(() => _childId = children[v].id),
        ),
        const _KidSafetyCard(),
        if (week.any((r) => r['kind'] == 'game'))
          InfoCard(
            color: context.tone.sand,
            child: Body(
              context.l.parentGamesWeek(toArabicDigits(week.where((r) => r['kind'] == 'game').length)),
              size: 10,
            ),
          ),
        AppCard(
          child: Row(
            children: [
              KidAvatar(child.avatar ?? defaultAvatar(child.gender ?? ''), size: 46),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Heading(child.name ?? '', size: 13),
                    Muted(
                      context.l.parentKidSummary(
                        toArabicDigits(stars),
                        toArabicDigits(ayahs),
                        toArabicDigits(surahsDone),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionLabel(context.l.thisWeek),
              KeyValueRow(context.l.kidMissions, toArabicDigits(missions)),
              KeyValueRow(context.l.kidHeard, context.l.nTales(tales)),
              KeyValueRow(
                context.l.parentMinutesToday,
                context.l.parentMinutesOf(toArabicDigits(minutesToday), toArabicDigits(child.dailyLimit ?? 20)),
              ),
              SizedBox(height: 6.u),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var d = 6; d >= 0; d--)
                    Builder(
                      builder: (context) {
                        final day = dateKey(DateTime.now().subtract(Duration(days: d)));
                        final count = perDay[day] ?? 0;
                        final peak = perDay.values.fold<int>(1, (a, b) => a > b ? a : b);
                        return Column(
                          children: [
                            AnimatedContainer(
                              duration: Motion.slow,
                              width: 14.u,
                              height: (6 + 40 * count / peak).u,
                              decoration: BoxDecoration(
                                color: count == 0 ? AppColors.line : AppColors.pineLight,
                                borderRadius: BorderRadius.circular(5.u),
                              ),
                            ),
                            SizedBox(height: 2.u),
                            Muted(toArabicDigits(day.substring(8)), size: 8.5),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        if (pending.isNotEmpty)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Heading(context.l.approvals),
                Body(context.l.prayedWithYou, size: 10),
                SizedBox(height: 4.u),
                Row(
                  children: [
                    Expanded(child: AppButton(context.l.yes, onTap: () => store.setKidState(pending.first, 'done'))),
                    SizedBox(width: 5.u),
                    Expanded(
                      child: AppButton(
                        context.l.notYet,
                        tone: ButtonTone.outline,
                        onTap: () => store.setKidState(pending.first, 'declined'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KeyValueRow(context.l.dailyLimit, context.l.nMinute(child.dailyLimit ?? 20)),
              Segmented(
                items: const ['15', '20', '30', '45'],
                selected: const [15, 20, 30, 45].indexOf(child.dailyLimit ?? 20).clamp(0, 3),
                onChanged: (v) => store.updateChild(child.id, dailyLimit: const [15, 20, 30, 45][v]),
              ),
            ],
          ),
        ),
        AppButton(
          context.l.editLook,
          tone: ButtonTone.soft,
          onTap: () => context.push('/child/${child.id}/avatar?after=parents'),
        ),
        AppButton(
          context.l.startChildHabit,
          tone: ButtonTone.soft,
          onTap: () => context.push('/flow/childhabit?then=${Uri.encodeComponent('/child-habit/summary')}'),
        ),
        AppButton(
          context.l.openChild,
          onTap: () async {
            await store.setSetting('active_profile', child.id);
            if (context.mounted) context.go('/kid');
          },
        ),
      ],
    );
  }
}

class ChildHabitSummaryScreen extends ConsumerWidget {
  const ChildHabitSummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final answers = ref.watch(_childHabitAnswers).valueOrNull ?? const {};
    final habit = answers[0] ?? context.l.chDefaultHabit;
    final who = answers[2] ?? context.l.chDefaultWho;
    final when = answers[3] ?? context.l.slotSleep;
    return AppScreen(
      title: context.l.choicesSummary,
      rafiq: false,
      footer: AppButton(
        context.l.start,
        onTap: () async {
          await ref.read(storeProvider).startHabit(title: habit, kind: 'child');
          if (context.mounted) context.pop();
        },
      ),
      children: [
        Muted(context.l.summaryNote, size: 10),
        AppCard(
          child: Column(
            children: [
              KeyValueRow(context.l.sumHabit, habit),
              KeyValueRow(context.l.withWhom, who),
              KeyValueRow(context.l.sumWhen, when),
              KeyValueRow(context.l.ifMissed, context.l.noPunish),
            ],
          ),
        ),
      ],
    );
  }
}

final _childHabitAnswers = storeQuery((s, _) => s.answers('childhabit'));

/// What a parent needs to trust the children's side, said plainly.
class _KidSafetyCard extends StatelessWidget {
  const _KidSafetyCard();

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final points = [l.kidSafeNoAds, l.kidSafeNoChat, l.kidSafeOffline, l.kidSafeSources, l.kidSafeTime];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Ic.shieldCheck, size: 15.u, color: context.tone.pine),
              SizedBox(width: 6.u),
              Expanded(child: Heading(l.kidSafeTitle, size: 11.5)),
            ],
          ),
          for (final p in points) ...[
            SizedBox(height: 5.u),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Ic.check, size: 12.u, color: context.tone.pine),
                SizedBox(width: 5.u),
                Expanded(child: Body(p, size: 9.8)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
