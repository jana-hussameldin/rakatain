import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/platform/services.dart';

/// A dua or short message an admin sent to everyone.
class Broadcast {
  const Broadcast({
    required this.id,
    required this.kind,
    required this.body,
    required this.createdAt,
    this.title,
    this.source,
  });

  factory Broadcast.fromRow(Map<String, dynamic> r) => Broadcast(
    id: r['id'] as String,
    kind: r['kind'] as String? ?? 'dua',
    title: r['title'] as String?,
    body: r['body'] as String,
    source: r['source'] as String?,
    createdAt: DateTime.parse(r['created_at'] as String),
  );

  final String id;
  final String kind;
  final String? title;
  final String body;
  final String? source;
  final DateTime createdAt;

  bool get isDua => kind == 'dua';
}

/// Latest broadcasts, newest first. Empty when the app has no backend.
final broadcastsProvider = FutureProvider<List<Broadcast>>((ref) async {
  final account = ref.watch(accountServiceProvider);
  if (account.status == AccountStatus.offline) return const [];
  final rows = await account.select(
    'broadcasts',
    columns: 'id,kind,title,body,source,created_at',
    order: 'created_at.desc',
    limit: 30,
  );
  return [
    for (final r in rows)
      if (r['id'] is String && r['body'] is String && r['created_at'] is String) Broadcast.fromRow(r),
  ];
});

/// The newest broadcast the user has not dismissed yet, if any.
final unseenBroadcastProvider = FutureProvider<Broadcast?>((ref) async {
  ref.watch(revisionProvider);
  final list = await ref.watch(broadcastsProvider.future);
  if (list.isEmpty) return null;
  final seen = await ref.read(storeProvider).setting('broadcast_seen');
  final newest = list.first;
  return seen != null && !newest.createdAt.isAfter(DateTime.parse(seen)) ? null : newest;
});

Future<void> markBroadcastsSeen(WidgetRef ref, Broadcast newest) =>
    ref.read(storeProvider).setSetting('broadcast_seen', newest.createdAt.toIso8601String());

/// Whether the signed-in account may send broadcasts. The server checks again
/// on every send; this only decides whether the screen is offered.
final isAdminProvider = FutureProvider<bool>((ref) async {
  final account = ref.watch(accountServiceProvider);
  ref.watch(accountChangesProvider);
  final id = account.userId;
  if (account.status != AccountStatus.signedIn || id == null) return false;
  final rows = await account.select('admins', where: {'user_id': id}, limit: 1);
  return rows.isNotEmpty;
});

final accountChangesProvider = StreamProvider<AccountStatus>((ref) => ref.watch(accountServiceProvider).changes);
