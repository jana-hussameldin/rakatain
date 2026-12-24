import 'dart:convert';

import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/curated_notices.dart';
import 'package:rakatain/core/platform/services.dart';

const _cacheKey = 'curated_notices';

/// The columns anyone may read; the rest are the admin's alone.
const _publicColumns = 'id,title,body,source,slot,mode,every_days,hijri_month,starts_on,ends_on,active';

/// The admin's notices as this device last fetched them, so reminders keep
/// planning them offline and before the next fetch.
Future<List<CuratedNotice>> curatedNotices(AppStore store) async {
  final raw = await store.setting(_cacheKey);
  if (raw == null) return const [];
  try {
    return parseCurated(jsonDecode(raw) as List);
  } on Object {
    return const [];
  }
}

/// Rows this version cannot read are left out.
List<CuratedNotice> parseCurated(List<Object?> rows) => [
  for (final r in rows)
    if (r is Map<String, dynamic>) CuratedNotice.fromJson(r),
].whereType<CuratedNotice>().toList();

/// Fetches the active notices and keeps them for the planner. Only active
/// rows can be read by anyone but an admin, so nothing else reaches a device.
Future<void> refreshCuratedNotices(AccountService account, AppStore store) async {
  if (account.status == AccountStatus.offline) return;
  final rows = await account.select('curated_notices', columns: _publicColumns, where: {'active': true}, limit: 300);
  final list = parseCurated(rows);
  await store.setSetting(_cacheKey, jsonEncode([for (final c in list) c.toJson()]));
}
