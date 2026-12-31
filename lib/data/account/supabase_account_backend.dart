import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_backend.dart';
import 'backend_config.dart';

/// The real [AccountBackend]: Google's account picker gives an ID token,
/// and Supabase signs in with it (D-272). Supabase keeps the session on
/// the phone, so the person stays signed in across restarts.
class SupabaseAccountBackend implements AccountBackend {
  SupabaseAccountBackend._(this._client, {required bool googleReady})
    : _googleReady = googleReady;

  final SupabaseClient _client;

  /// Whether Google sign-in started. When it didn't, someone already signed
  /// in stays so, and only signing in is off.
  final bool _googleReady;

  /// The started client, for the sync service (5c-1), which acts with the
  /// same session.
  SupabaseClient get client => _client;

  /// Starts Supabase and Google sign-in. Call once, in `main()`.
  static Future<SupabaseAccountBackend> start() async {
    await Supabase.initialize(
      url: BackendConfig.supabaseUrl,
      publishableKey: BackendConfig.supabasePublishableKey,
    );
    return SupabaseAccountBackend._(
      Supabase.instance.client,
      googleReady: await _startGoogle(),
    );
  }

  static Future<bool> _startGoogle() async {
    final iPhone = defaultTargetPlatform == TargetPlatform.iOS;
    // Without its client id, Google's iOS code stops the whole app when
    // someone signs in, so it's never started.
    if (iPhone && BackendConfig.googleIosClientId == null) return false;
    try {
      await GoogleSignIn.instance.initialize(
        clientId: iPhone ? BackendConfig.googleIosClientId : null,
        serverClientId: BackendConfig.googleWebClientId,
      );
      return true;
    } catch (e, st) {
      debugPrint('Google sign-in unavailable: $e\n$st');
      return false;
    }
  }

  @override
  bool get available => true;

  @override
  AccountUser? get currentUser => _user(_client.auth.currentUser);

  @override
  Stream<AccountUser?> get userChanges =>
      _client.auth.onAuthStateChange.map((s) => _user(s.session?.user));

  @override
  Future<AccountUser?> signInWithGoogle() async {
    if (!_googleReady) {
      throw const AccountException("Signing in doesn't work here yet.");
    }
    final GoogleSignInAccount google;
    try {
      google = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw AccountException(
        "Google sign-in didn't work (${e.code.name}). Try again.",
      );
    }
    final idToken = google.authentication.idToken;
    if (idToken == null) {
      throw const AccountException("Google didn't confirm the account.");
    }
    try {
      final res = await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      final user = _user(res.user);
      if (user == null) {
        throw const AccountException("The server didn't sign you in.");
      }
      return AccountUser(
        id: user.id,
        email: user.email ?? google.email,
        name: user.name ?? google.displayName,
        photoUrl: user.photoUrl ?? google.photoUrl,
      );
    } on AuthException catch (e) {
      throw AccountException("The server didn't sign you in: ${e.message}");
    } on SocketException {
      throw const AccountException(_offline);
    } on ClientException {
      throw const AccountException(_offline);
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
    if (!_googleReady) return;
    try {
      await GoogleSignIn.instance.signOut();
    } on GoogleSignInException {
      // Signed out of the app either way.
    }
  }

  @override
  Future<RemoteProfile?> fetchProfile(String userId) async {
    final row = await _client
        .from('profiles')
        .select('id, user_id, display_name, photo_url')
        .eq('user_id', userId)
        .maybeSingle();
    if (row == null) return null;
    return RemoteProfile(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      displayName: row['display_name'] as String,
      photoUrl: row['photo_url'] as String?,
    );
  }

  @override
  Future<void> saveProfile(RemoteProfile profile) =>
      _client.from('profiles').upsert({
        'id': profile.id,
        'user_id': profile.userId,
        'display_name': profile.displayName,
        'photo_url': profile.photoUrl,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });

  static const _offline =
      "Couldn't reach the server. Check the internet connection and try "
      'again.';

  static AccountUser? _user(User? user) {
    if (user == null) return null;
    final meta = user.userMetadata ?? const {};
    return AccountUser(
      id: user.id,
      email: user.email,
      name: (meta['full_name'] ?? meta['name']) as String?,
      photoUrl: (meta['avatar_url'] ?? meta['picture']) as String?,
    );
  }
}
