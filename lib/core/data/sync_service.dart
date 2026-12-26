import 'dart:async';
import 'dart:convert';

import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/platform/services.dart';

/// Pushes the outbox and pulls changes when an account is signed in. Rows carry
/// stable ids, so resending is harmless, and the newest `updated_at` wins.
class SyncService {
  SyncService(this._store, this._account);

  final AppStore _store;
  final AccountService _account;
  Future<void>? _current;

  static const _owner = 'sync_owner';
  static const _guest = 'sync_guest_adult';
  static const _page = 500;

  void start() {
    unawaited(run());
    _account.changes.listen((status) {
      if (status == AccountStatus.signedIn) unawaited(run());
    });
  }

  /// Callers that arrive while a pass is running share it.
  Future<void> run() => _current ??= _run().whenComplete(() => _current = null);

  Future<void> _run() async {
    if (_account.status != AccountStatus.signedIn) return;
    try {
      await _claimDevice();
      await _push();
      await _pull();
      await _foldGuest();
      await _push();
    } on Object {
      // No connection or server trouble: the outbox keeps the changes for later.
    }
  }

  /// A different account signing in must never receive the previous owner's
  /// rows. What the reader did before signing in at all is kept: a new account
  /// adopts it, and an account that already has its own profile takes it in
  /// under that profile (see [_foldGuest]).
  Future<void> _claimDevice() async {
    final user = _account.userId;
    if (user == null) throw StateError('Signed in without a user id');
    final owner = await _store.setting(_owner);
    if (owner == user) return;
    if (owner != null) {
      await _store.resetSyncedData();
    } else if (await _store.adultProfile() case final guest?) {
      await _store.setSetting(_guest, guest.id);
    }
    await _store.setSetting(_owner, user);
  }

  /// Once the account's rows are in, the profile made without an account is
  /// folded into the account's own, so the reader sees one name with
  /// everything they did on both.
  Future<void> _foldGuest() async {
    final guest = await _store.setting(_guest);
    if (guest == null) return;
    await _store.foldAdultInto(guest);
    await _store.setSetting(_guest, null);
  }

  /// A row the server refuses (a table not created there yet, say) stays in
  /// the outbox for the next pass and does not hold back the rows after it.
  /// The loop ends when a whole pass sends nothing, as when offline.
  Future<void> _push() async {
    var sent = true;
    while (sent) {
      sent = false;
      final batch = await _store.pendingOutbox();
      if (batch.isEmpty) return;
      for (final item in batch) {
        final table = item['table_name']! as String;
        try {
          if (item['op'] == 'delete') {
            await _account.remove(table, item['row_id']! as String);
          } else {
            await _account.upsert(
              table,
              (jsonDecode(item['payload']! as String) as Map<String, dynamic>).cast<String, Object?>(),
            );
          }
        } on Object {
          continue;
        }
        await _store.clearOutbox(item['id']! as String);
        sent = true;
      }
    }
  }

  Future<void> _pull() async {
    for (final table in syncedTables) {
      try {
        await _pullTable(table);
      } on Object {
        // One table failing to answer does not keep the others from syncing.
      }
    }
  }

  Future<void> _pullTable(String table) async {
    final key = 'sync_cursor:$table';
    var since = int.tryParse(await _store.setting(key) ?? '') ?? 0;
    while (true) {
      final rows = await _account.rowsSince(table, since);
      for (final row in rows) {
        await _store.applyRemote(table, row);
        final stamp = row['updated_at'];
        if (stamp is int && stamp > since) since = stamp;
      }
      await _store.setSetting(key, '$since');
      if (rows.length < _page) break;
    }
  }
}
