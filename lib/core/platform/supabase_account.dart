import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Used when the build carries no backend keys. Reads return nothing and writes
/// report that the service is unavailable, so the device-only features keep going.
class OfflineAccountService implements AccountService {
  @override
  AccountStatus get status => AccountStatus.offline;
  @override
  String? get email => null;
  @override
  String? get userId => null;
  @override
  Stream<AccountStatus> get changes => const Stream.empty();
  @override
  Future<CodeResult> sendEmailCode(String email) async => CodeResult.failed;
  @override
  Future<CodeResult> verifyEmailCode(String email, String code) async => CodeResult.failed;
  @override
  Future<CodeResult> signInWithPassword(String email, String password) async => CodeResult.failed;
  @override
  Future<bool> sendPasswordReset(String email) async => false;
  @override
  Future<bool> updatePassword(String password) async => false;
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<void> saveContact({required String name, required String phone}) async {}
  @override
  Future<bool> signInWithGoogle() async => false;
  @override
  Future<bool> signInWithApple() async => false;
  @override
  Future<void> signOut() async {}
  @override
  Future<void> deleteAccount() async {}
  @override
  Future<void> upsert(String table, Map<String, Object?> row) async {}
  @override
  Future<void> remove(String table, String id) async {}
  @override
  Future<List<Map<String, Object?>>> rowsSince(String table, int updatedAfter) async => const [];
  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    Map<String, Object?> where = const {},
    String? order,
    int limit = 50,
    String columns = '*',
  }) async => const [];
  @override
  Future<Map<String, dynamic>?> callFunction(String name, Map<String, Object?> body, {bool public = false}) async =>
      null;
  @override
  Future<Object?> rpc(String name, [Map<String, Object?> params = const {}]) async => null;
}

class SupabaseAccountService implements AccountService {
  SupabaseAccountService._();

  /// The installed app returns through its deep link; the web build returns
  /// to the page it was opened from.
  static String get _redirect =>
      kIsWeb ? Uri.base.replace(query: '', fragment: '').toString() : 'com.rakatain.app://login-callback';

  static Future<SupabaseAccountService> connect({required String url, required String anonKey}) async {
    await Supabase.initialize(
      url: url,
      // ignore: deprecated_member_use
      anonKey: anonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        localStorage: _SecureSessionStorage(),
        pkceAsyncStorage: _SecurePkceStorage(),
      ),
    );
    final service = SupabaseAccountService._();
    // Back from Google or Apple in the browser: the page reloaded with a code
    // in its address, which turns into a session shortly after start.
    if (kIsWeb && Uri.base.queryParameters.containsKey('code') && service.status != AccountStatus.signedIn) {
      try {
        await service._client.auth.onAuthStateChange
            .firstWhere((s) => s.session != null)
            .timeout(const Duration(seconds: 8));
      } on Object {
        // An expired or reused code: the user simply stays signed out.
      }
    }
    return service;
  }

  SupabaseClient get _client => Supabase.instance.client;

  @override
  AccountStatus get status => _client.auth.currentSession == null ? AccountStatus.signedOut : AccountStatus.signedIn;

  @override
  String? get email => _client.auth.currentUser?.email;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Stream<AccountStatus> get changes => _client.auth.onAuthStateChange.map((_) => status);

  @override
  Future<CodeResult> sendEmailCode(String email) async {
    try {
      await _client.auth.signInWithOtp(email: email, emailRedirectTo: _redirect);
      return CodeResult.accepted;
    } on AuthException catch (e) {
      return _classify(e);
    } on Exception {
      return CodeResult.failed;
    }
  }

  @override
  Future<CodeResult> verifyEmailCode(String email, String code) async {
    try {
      final res = await _client.auth.verifyOTP(email: email, token: code, type: OtpType.email);
      return res.session == null ? CodeResult.wrong : CodeResult.accepted;
    } on AuthException catch (e) {
      return _classify(e, invalid: CodeResult.wrong);
    } on Exception {
      return CodeResult.failed;
    }
  }

  @override
  Future<CodeResult> signInWithPassword(String email, String password) async {
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
      return CodeResult.accepted;
    } on AuthException catch (e) {
      if (e.code != 'invalid_credentials') return _classify(e);
    } on Exception {
      return CodeResult.failed;
    }
    // No account under this address yet: the first sign-in creates it.
    try {
      final res = await _client.auth.signUp(email: email, password: password);
      return res.session == null ? CodeResult.failed : CodeResult.accepted;
    } on AuthException catch (e) {
      final code = e.code ?? '';
      if (code == 'user_already_exists' || code == 'email_exists') return CodeResult.wrong;
      return _classify(e);
    } on Exception {
      return CodeResult.failed;
    }
  }

  @override
  Future<bool> sendPasswordReset(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email, redirectTo: _redirect);
      return true;
    } on Exception {
      return false;
    }
  }

  @override
  Future<bool> updatePassword(String password) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
      return true;
    } on Exception {
      return false;
    }
  }

  @override
  Stream<void> get passwordRecovery =>
      _client.auth.onAuthStateChange.where((s) => s.event == AuthChangeEvent.passwordRecovery);

  @override
  Future<void> saveContact({required String name, required String phone}) async {
    if (status != AccountStatus.signedIn) return;
    try {
      await _client.auth.updateUser(
        UserAttributes(data: {'display_name': name, 'name': name, if (phone.isNotEmpty) 'phone_number': phone}),
      );
    } on Exception {
      // Kept on the device; the next save carries it to the account.
    }
  }

  static CodeResult _classify(AuthException e, {CodeResult invalid = CodeResult.failed}) {
    final code = e.code ?? '';
    if (e.statusCode == '429' || code.contains('rate_limit')) return CodeResult.tooMany;
    if (code == 'otp_expired') return CodeResult.expired;
    if (e.statusCode == '400' || e.statusCode == '401' || e.statusCode == '403') return invalid;
    return CodeResult.failed;
  }

  @override
  Future<bool> signInWithGoogle() => _oauth(OAuthProvider.google);

  @override
  Future<bool> signInWithApple() => _oauth(OAuthProvider.apple);

  Future<bool> _oauth(OAuthProvider provider) async {
    try {
      return await _client.auth.signInWithOAuth(provider, redirectTo: _redirect);
    } on Exception {
      return false;
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<void> deleteAccount() async {
    await _client.functions.invoke('delete-account');
    await _client.auth.signOut();
  }

  @override
  Future<void> upsert(String table, Map<String, Object?> row) async {
    await _client.from(table).upsert({...row, 'user_id': _client.auth.currentUser!.id}, onConflict: 'user_id,id');
  }

  @override
  Future<void> remove(String table, String id) async {
    await _client.from(table).delete().eq('id', id).eq('user_id', _client.auth.currentUser!.id);
  }

  @override
  Future<List<Map<String, Object?>>> rowsSince(String table, int updatedAfter) async {
    final rows = await _client.from(table).select().gt('updated_at', updatedAfter).order('updated_at').limit(500);
    return [for (final r in rows) Map<String, Object?>.of(r)..remove('user_id')];
  }

  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    Map<String, Object?> where = const {},
    String? order,
    int limit = 50,
    String columns = '*',
  }) async {
    try {
      PostgrestFilterBuilder<PostgrestList> query = _client.from(table).select(columns);
      where.forEach((k, v) => query = query.eq(k, v as Object));
      if (order == null) return await query.limit(limit);
      // "column.desc" sorts newest first; a bare column sorts ascending.
      final descending = order.endsWith('.desc');
      final column = descending ? order.substring(0, order.length - 5) : order;
      final rows = await query.order(column, ascending: !descending).limit(limit);
      return rows;
    } on PostgrestException {
      return const [];
    } on Exception {
      return const [];
    }
  }

  @override
  Future<Map<String, dynamic>?> callFunction(String name, Map<String, Object?> body, {bool public = false}) async {
    if (!public && status != AccountStatus.signedIn) return null;
    try {
      // A stalled connection fails like an offline one instead of hanging the screen.
      final res = await _client.functions.invoke(name, body: body).timeout(const Duration(seconds: 25));
      return res.data is Map<String, dynamic> ? res.data as Map<String, dynamic> : <String, dynamic>{};
    } on FunctionException catch (e) {
      // A refusal from the function comes back as data, so callers can say why.
      final details = e.details;
      final reason = details is Map && details['error'] != null ? '${details['error']}' : '${e.status}';
      return {'error': reason, 'status': e.status};
    }
  }

  @override
  Future<Object?> rpc(String name, [Map<String, Object?> params = const {}]) async {
    if (status != AccountStatus.signedIn) return null;
    try {
      return await _client.rpc<Object?>(name, params: params).timeout(const Duration(seconds: 25));
    } on PostgrestException {
      return null;
    } on Exception {
      return null;
    }
  }
}

/// Keeps the session and refresh token in the platform keystore instead of
/// plain shared preferences.
class _SecureSessionStorage extends LocalStorage {
  const _SecureSessionStorage();

  static const _key = 'rakatain.session';
  static const _storage = FlutterSecureStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: _key);

  @override
  Future<String?> accessToken() => _storage.read(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) => _storage.write(key: _key, value: persistSessionString);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _key);
}

class _SecurePkceStorage extends GotrueAsyncStorage {
  const _SecurePkceStorage();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> getItem({required String key}) => _storage.read(key: 'rakatain.pkce.$key');

  @override
  Future<void> setItem({required String key, required String value}) =>
      _storage.write(key: 'rakatain.pkce.$key', value: value);

  @override
  Future<void> removeItem({required String key}) => _storage.delete(key: 'rakatain.pkce.$key');
}
