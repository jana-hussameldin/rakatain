import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/features/barakah/barakah_screen.dart';
import 'package:rakatain/features/broadcast/admin_dashboard_screen.dart';
import 'package:rakatain/features/broadcast/broadcast_screens.dart';
import 'package:rakatain/features/broadcast/curated_notices_screens.dart';
import 'package:rakatain/features/alarm/alarm_screens.dart';
import 'package:rakatain/features/alarm/qiyam_screens.dart';
import 'package:rakatain/features/flow/flow_screen.dart';
import 'package:rakatain/features/habit/habit_screens.dart';
import 'package:rakatain/features/hifz/hifz_screens.dart';
import 'package:rakatain/features/offline/offline_screen.dart';
import 'package:rakatain/features/home/daypart_mode.dart';
import 'package:rakatain/features/home/home_screen.dart';
import 'package:rakatain/features/kid/kid_learn.dart';
import 'package:rakatain/features/kid/kid_play.dart';
import 'package:rakatain/features/kid/kid_screens.dart';
import 'package:rakatain/features/library/people_screens.dart';
import 'package:rakatain/features/library/sunnah_screens.dart';
import 'package:rakatain/features/library/radio_screen.dart';
import 'package:rakatain/features/library/recitation_screens.dart';
import 'package:rakatain/features/library/verse_screens.dart';
import 'package:rakatain/features/learn/day_facts.dart';
import 'package:rakatain/features/learn/learn_screens.dart';
import 'package:rakatain/features/more/community_screens.dart';
import 'package:rakatain/features/more/more_screens.dart';
import 'package:rakatain/features/onboarding/intake_screens.dart';
import 'package:rakatain/features/onboarding/sign_in.dart';
import 'package:rakatain/features/onboarding/welcome_screens.dart';
import 'package:rakatain/features/prayer/permissions_screen.dart';
import 'package:rakatain/features/prayer/prayer_screens.dart';
import 'package:rakatain/features/quran/mushaf_screen.dart';
import 'package:rakatain/features/quran/player_screens.dart';
import 'package:rakatain/features/quran/quran_index_screens.dart';
import 'package:rakatain/features/rafiq/explain_screen.dart';
import 'package:rakatain/features/ramadan/ramadan_plan.dart';
import 'package:rakatain/features/rafiq/rafiq_screen.dart';
import 'package:rakatain/features/sahaba/sahaba_screens.dart';
import 'package:rakatain/features/settings/inbox_screen.dart';
import 'package:rakatain/features/settings/notice_mix_screen.dart';
import 'package:rakatain/features/settings/settings_screens.dart';
import 'package:rakatain/features/test/meaning_quiz.dart';
import 'package:rakatain/features/tools/circle_screens.dart';
import 'package:rakatain/features/tools/find_screens.dart';
import 'package:rakatain/features/tools/self_screens.dart';
import 'package:rakatain/features/tools/tadabbur_screen.dart';
import 'package:rakatain/features/tools/widget_screen.dart';
import 'package:rakatain/features/test/test_screens.dart';
import 'package:rakatain/features/worship/adhkar_screens.dart';
import 'package:rakatain/features/worship/hisn_screens.dart';
import 'package:rakatain/features/worship/private_screens.dart';

class AppRoute {
  const AppRoute(this.path, this.builder);
  final String path;
  final Widget Function(GoRouterState state) builder;
}

extension _Query on GoRouterState {
  String? q(String key) => uri.queryParameters[key];
  int? qi(String key) => int.tryParse(uri.queryParameters[key] ?? '');
  String p(String key) => pathParameters[key]!;
  int pi(String key) => int.parse(pathParameters[key]!);
}

final tabRoutes = <AppRoute>[
  AppRoute('/home', (s) => const HomeScreen()),
  AppRoute('/quran', (s) => const QuranIndexScreen()),
  AppRoute('/habit', (s) => const HabitTabScreen()),
  AppRoute('/worship', (s) => const WorshipScreen()),
  AppRoute('/more', (s) => const MoreScreen()),
];

/// Switches to a tab, which lives in the shell, or pushes any other screen
/// on top of the current one. Pushing a tab would stack a second, empty shell.
void openRoute(BuildContext context, String route) {
  final path = Uri.parse(route).path;
  if (tabRoutes.any((tab) => tab.path == path)) {
    context.go(route);
  } else {
    context.push(route);
  }
}

final appRoutes = <AppRoute>[
  AppRoute('/welcome', (s) => const WelcomeScreen()),
  AppRoute('/signup', (s) => const SignupScreen()),
  AppRoute('/signup/email', (s) => EmailScreen(existing: s.q('existing') == '1')),
  AppRoute('/audience', (s) => const AudienceScreen()),
  AppRoute('/reset-password', (s) => const ResetPasswordScreen()),
  AppRoute('/intake', (s) => IntakeScreen(single: s.q('single') == '1', edit: s.q('edit') == '1')),
  AppRoute('/plan', (s) => const FirstPlanScreen()),
  AppRoute('/permissions', (s) => const PermissionsScreen()),
  AppRoute('/who', (s) => const WhoScreen()),
  AppRoute('/flow/:part', (s) => FlowScreen(part: s.p('part'), then: s.q('then') ?? '/home', only: s.qi('only'))),
  AppRoute('/alarm/setup', (s) => AlarmSetupScreen(next: s.q('next'))),
  AppRoute('/alarm/ring', (s) => AlarmRingScreen(alarmId: s.qi('id'), attempt: s.qi('attempt') ?? 0)),
  AppRoute('/alarm/verify', (s) => const AlarmVerifyScreen()),
  AppRoute('/alarm/after', (s) => const AlarmAfterScreen()),
  AppRoute('/alarm/buddy', (s) => const AlarmBuddyScreen()),
  AppRoute('/qiyam', (s) => QiyamWhyScreen(rakaat: s.qi('rakaat'), verses: s.qi('verses'))),
  AppRoute('/qiyam/plan', (s) => const QiyamPlanScreen()),
  AppRoute('/qiyam/ring', (s) => QiyamRingScreen(alarmId: s.qi('id'))),
  AppRoute('/qibla', (s) => const QiblaScreen()),
  AppRoute('/qibla/calibrate', (s) => const CalibrateScreen()),
  AppRoute('/prayer/log', (s) => const PrayerLogScreen()),
  AppRoute('/prayer/next-step', (s) => const NextStepScreen()),
  AppRoute('/prayer/understand', (s) => const UnderstandPrayerScreen()),
  AppRoute('/prayer/where', (s) => const WhereToPrayScreen()),
  AppRoute('/barakah', (s) => const BarakahScreen()),
  AppRoute('/progress', (s) => const ProgressScreen()),
  AppRoute('/achievements', (s) => const AchievementsScreen()),
  AppRoute('/nawafil', (s) => const NawafilScreen()),
  AppRoute('/nawafil/:id', (s) => NafilaScreen(id: s.p('id'))),
  AppRoute('/fasting', (s) => const FastingScreen()),
  AppRoute(
    '/mushaf',
    (s) => MushafScreen(
      page: s.qi('page'),
      surah: s.qi('surah'),
      ayah: s.qi('ayah'),
      visit: s.q('visit') == '1',
      khatma: s.q('khatma') == '1',
    ),
  ),
  AppRoute('/ayah/:s/:a', (s) => AyahMenuScreen(surah: s.pi('s'), ayah: s.pi('a'))),
  AppRoute('/ayah/:s/:a/explain', (s) => AyahExplainScreen(surah: s.pi('s'), ayah: s.pi('a'), tab: s.qi('tab') ?? 0)),
  AppRoute('/ayah/:s/:a/repeat', (s) => AyahRepeatScreen(surah: s.pi('s'), ayah: s.pi('a'))),
  AppRoute('/reciters', (s) => const RecitersScreen()),
  AppRoute('/player', (s) => const PlayerScreen()),
  AppRoute('/khatma', (s) => const KhatmaScreen()),
  AppRoute('/saved', (s) => const SavedScreen()),
  AppRoute('/collections', (s) => const CollectionsScreen()),
  AppRoute('/collections/:id', (s) => CollectionScreen(id: s.p('id'))),
  AppRoute('/surah-story/:n', (s) => SurahStoryScreen(surah: s.pi('n'))),
  AppRoute('/learn-read', (s) => const LearnToReadScreen()),
  AppRoute('/hifz', (s) => const HifzPlanScreen()),
  AppRoute('/hifz/summary', (s) => const HifzSummaryScreen()),
  AppRoute(
    '/hifz/ayah',
    (s) => HifzAyahScreen(surah: s.qi('surah') ?? 67, ayah: s.qi('ayah') ?? 1, review: s.q('review') == '1'),
  ),
  AppRoute('/maqraa', (s) => const MaqraaScreen()),
  AppRoute('/prayer-surahs', (s) => const PrayerSurahsScreen()),
  AppRoute('/prayer-surahs/week', (s) => const PrayerSurahWeekScreen()),
  AppRoute('/test', (s) => const TestHomeScreen()),
  AppRoute('/test/meaning', (s) => const MeaningPickScreen()),
  AppRoute('/test/meaning/:s', (s) => MeaningQuizScreen(surah: s.pi('s'))),
  AppRoute('/test/topics', (s) => const QuizTopicsScreen()),
  AppRoute('/test/quiz', (s) => QuizScreen(retry: s.q('retry') == '1', subject: s.q('topic'))),
  AppRoute('/test/surah', (s) => SurahTestScreen(surah: s.qi('surah') ?? 67)),
  AppRoute('/test/recite', (s) => ReciteScreen(surah: s.qi('surah') ?? 67, ayah: s.qi('ayah') ?? 1)),
  AppRoute(
    '/test/result',
    (s) => ReciteResultScreen(
      surah: s.qi('surah') ?? 67,
      ayah: s.qi('ayah') ?? 1,
      correct: s.qi('correct') ?? 0,
      total: s.qi('total') ?? 0,
      heard: s.q('heard') ?? '',
    ),
  ),
  AppRoute('/test/retake', (s) => RetakeScreen(correct: s.qi('correct') ?? 0, total: s.qi('total') ?? 0)),
  AppRoute('/tajweed', (s) => const TajweedScreen()),
  AppRoute('/tajweed/:i', (s) => TajweedLessonScreen(index: s.pi('i'))),
  AppRoute('/fiqh', (s) => const FiqhScreen()),
  AppRoute('/fiqh/:i', (s) => FiqhLessonScreen(index: s.pi('i'))),
  AppRoute('/facts', (s) => DayFactsScreen(kind: DayFactKind.values.asNameMap()[s.q('kind')] ?? DayFactKind.stories)),
  AppRoute('/names', (s) => const NamesScreen()),
  AppRoute('/names/:i', (s) => NameScreen(index: s.pi('i'))),
  AppRoute('/habit/summary', (s) => const HabitSummaryScreen()),
  AppRoute('/habit/pick', (s) => const HabitOfferScreen(back: true)),
  AppRoute('/habit/setup/:key', (s) => HabitSetupScreen(habitKey: s.p('key'))),
  AppRoute('/night-message', (s) => const NightMessageScreen()),
  AppRoute('/weekly-trait', (s) => const WeeklyTraitScreen()),
  AppRoute('/adhkar', (s) => const AdhkarListScreen()),
  AppRoute('/adhkar/:c', (s) => AdhkarListScreen(category: s.p('c'))),
  AppRoute('/adhkar/:c/run', (s) => DhikrRunScreen(category: s.p('c'), start: s.qi('start'))),
  AppRoute('/tasbih', (s) => const TasbihScreen()),
  AppRoute('/tasbih/style', (s) => const TasbihStyleScreen()),
  AppRoute('/duas', (s) => const DuaScreen()),
  AppRoute('/hisn', (s) => const HisnScreen()),
  AppRoute('/hisn/:i', (s) => HisnChapterScreen(index: s.pi('i'))),
  AppRoute('/my-duas', (s) => const MyDuasScreen()),
  AppRoute('/repentance', (s) => const RepentanceScreen()),
  AppRoute('/night-review', (s) => const NightReviewScreen()),
  AppRoute('/week-report', (s) => const WeeklyReportScreen()),
  AppRoute('/rafiq', (s) => RafiqScreen(ask: s.q('ask'))),
  AppRoute('/explain/hadith', (s) => HadithExplainScreen(citation: s.q('src') ?? '', text: s.q('text') ?? '')),
  AppRoute('/explain/ayah', (s) => VerseMeaningScreen(surah: (s.qi('s') ?? 1).clamp(1, 114), ayah: s.qi('a') ?? 1)),
  AppRoute('/rafiq/privacy', (s) => const RafiqPrivacyScreen()),
  AppRoute('/support', (s) => const SupportScreen()),
  AppRoute('/stories', (s) => const StoriesScreen()),
  AppRoute('/kid/rafiq', (s) => const KidRafiqScreen()),
  AppRoute('/kid/play/:game', (s) => KidGameScreen(game: s.p('game'))),
  AppRoute('/sahaba', (s) => SahabaScreen(group: s.q('group') ?? 'sahaba')),
  AppRoute(
    '/sahaba/:id',
    (s) => CompanionStoryScreen(id: s.p('id'), today: s.q('today') == '1', kid: s.q('kid') == '1'),
  ),
  AppRoute('/stories/:id', (s) => StoryScreen(id: s.p('id'))),
  AppRoute('/seerah', (s) => const SeerahScreen()),
  AppRoute('/seerah/:i', (s) => SeerahEventScreen(index: s.pi('i'))),
  AppRoute('/sunnah', (s) => const SunnahScreen()),
  AppRoute('/sunnah/:c', (s) => SunnahCollectionScreen(collection: s.p('c'))),
  AppRoute('/sunnah/:c/:b', (s) => SunnahBookScreen(collection: s.p('c'), book: s.pi('b'))),
  AppRoute('/daily-fiqh', (s) => const DailyFiqhScreen()),
  AppRoute('/new-muslim', (s) => const NewMuslimScreen()),
  AppRoute('/listen', (s) => const ListenScreen()),
  AppRoute('/radio', (s) => const QuranRadioScreen()),
  AppRoute('/recitations', (s) => const RecitationsScreen()),
  AppRoute('/recitations/:id', (s) => ReciterScreen(id: s.pi('id'))),
  AppRoute('/verse', (s) => const VerseForYouScreen()),
  AppRoute('/verse/:topic', (s) => VerseTopicScreen(topic: s.p('topic'))),
  AppRoute('/verse/:topic/:i', (s) => VerseShareScreen(topic: s.p('topic'), index: s.pi('i'))),
  AppRoute('/people', (s) => const PeopleScreen()),
  AppRoute('/people/:id', (s) => PersonScreen(id: s.p('id'))),
  AppRoute('/strengths', (s) => const StrengthsScreen()),
  AppRoute('/search', (s) => const AppSearchScreen()),
  AppRoute('/identify', (s) => const IdentifyScreen()),
  AppRoute('/tadabbur', (s) => const TadabburScreen()),
  AppRoute('/similar', (s) => SimilarScreen(surah: s.qi('surah'), ayah: s.qi('ayah'))),
  AppRoute('/sleep', (s) => const SleepScreen()),
  AppRoute('/mode/:part', (s) => DaypartModeScreen(part: s.p('part'))),
  AppRoute('/qada', (s) => const QadaScreen()),
  AppRoute('/excused', (s) => const ExcusedScreen()),
  AppRoute('/journal', (s) => const JournalScreen()),
  AppRoute('/journal/:s/:a', (s) => JournalEntryScreen(surah: s.pi('s'), ayah: s.pi('a'))),
  AppRoute('/travel', (s) => const TravelScreen()),
  AppRoute('/circles', (s) => const CirclesScreen()),
  AppRoute('/circles/:id', (s) => CircleScreen(id: s.p('id'))),
  AppRoute('/memorial', (s) => const CirclesScreen(memorial: true)),
  AppRoute('/widgets', (s) => const WidgetsScreen()),
  AppRoute('/zakat', (s) => const ZakatScreen()),
  AppRoute('/piggy', (s) => const PiggyScreen()),
  AppRoute('/charities', (s) => const CharitiesScreen()),
  AppRoute('/refer', (s) => const ReferScreen()),
  AppRoute('/kin', (s) => const KinScreen()),
  AppRoute('/seasons', (s) => const SeasonsScreen()),
  AppRoute('/seasons/:id', (s) => SeasonScreen(id: s.p('id'))),
  AppRoute('/ramadan', (s) => const RamadanScreen()),
  AppRoute('/ramadan/plan', (s) => const RamadanPlanScreen()),
  AppRoute('/after-ramadan', (s) => const AfterRamadanScreen()),
  AppRoute('/cards', (s) => const CardsScreen()),
  AppRoute('/ask', (s) => const AskScreen()),
  AppRoute('/ask/sheikh', (s) => const AskSheikhScreen()),
  AppRoute('/ask/bank', (s) => QuestionBankScreen(topic: s.q('topic'))),
  AppRoute('/youth', (s) => const YouthScreen()),
  AppRoute('/pray-for-me', (s) => const PrayForMeScreen()),
  AppRoute('/add-info', (s) => const AddInfoScreen()),
  AppRoute('/family-khatma', (s) => const FamilyKhatmaScreen()),
  AppRoute('/your-time', (s) => const YourTimeScreen()),
  AppRoute('/messages', (s) => const MessagesScreen()),
  AppRoute('/admin/broadcast', (s) => const BroadcastComposeScreen()),
  AppRoute('/admin/stats', (s) => const AdminDashboardScreen()),
  AppRoute('/admin/notices', (s) => const CuratedNoticesScreen()),
  AppRoute(
    '/admin/notices/edit',
    (s) => CuratedEditScreen(id: s.q('id'), body: s.q('body'), title: s.q('title'), source: s.q('source')),
  ),
  AppRoute('/settings', (s) => const SettingsScreen()),
  AppRoute('/notifications', (s) => const InboxScreen()),
  AppRoute('/settings/notifications', (s) => const NotificationSettingsScreen()),
  AppRoute('/settings/notice-mix', (s) => const NoticeMixScreen()),
  AppRoute('/settings/display', (s) => const DisplaySettingsScreen()),
  AppRoute('/settings/prayer', (s) => const PrayerSettingsScreen()),
  AppRoute('/settings/accessibility', (s) => const AccessibilityScreen()),
  AppRoute('/settings/sources', (s) => const SourcesScreen()),
  AppRoute('/settings/account', (s) => const AccountScreen()),
  AppRoute('/settings/offline', (s) => const OfflineScreen()),
  AppRoute('/child/add', (s) => AddChildScreen(after: s.q('after'))),
  AppRoute('/child/:id/avatar', (s) => AvatarScreen(childId: s.p('id'), after: s.q('after'))),
  AppRoute('/child-habit/summary', (s) => const ChildHabitSummaryScreen()),
  AppRoute('/kid', (s) => const KidShell()),
  AppRoute('/kid/value', (s) => KidValueScreen(index: int.tryParse(s.q('i') ?? ''))),
  AppRoute('/kid/review', (s) => const KidReviewScreen()),
  AppRoute('/parents/gate', (s) => const ParentGateScreen()),
  AppRoute('/parents', (s) => const ParentDashboardScreen()),
];
