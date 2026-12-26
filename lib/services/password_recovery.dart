import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/app_constants.dart';

enum RecoveryStep { idle, request, verifying, reset, expired, complete }

class PasswordRecovery extends ValueNotifier<RecoveryStep> {
  PasswordRecovery({SupabaseClient? client})
    : _provided = client,
      super(RecoveryStep.idle);
  static final instance = PasswordRecovery();
  static const callback = 'com.example.newyummy://auth/reset';

  // Persist the PKCE verifier across cold starts, never the recovery session.
  final SupabaseClient? _provided;
  late final _client =
      _provided ??
      SupabaseClient(
        AppConstants.supabaseUrl,
        AppConstants.supabaseAnonKey,
        authOptions: AuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          autoRefreshToken: false,
          pkceAsyncStorage: SharedPreferencesGotrueAsyncStorage(),
        ),
      );

  void listenForLinks() {
    AppLinks().uriLinkStream.listen(
      handleLink,
      onError: (Object _) => value = RecoveryStep.expired,
    );
  }

  Future<void> request(String email) =>
      _client.auth.resetPasswordForEmail(email, redirectTo: callback);

  Future<void> handleLink(Uri uri) async {
    if (uri.scheme != 'com.example.newyummy' ||
        uri.authority != 'auth' ||
        uri.path != '/reset' ||
        value == RecoveryStep.verifying ||
        value == RecoveryStep.reset) {
      return;
    }
    final code = uri.queryParameters['code'];
    if (code == null ||
        code.isEmpty ||
        uri.queryParameters.containsKey('error')) {
      value = RecoveryStep.expired;
      return;
    }
    value = RecoveryStep.verifying;
    try {
      final result = await _client.auth.exchangeCodeForSession(code);
      value = result.redirectType == AuthChangeEvent.passwordRecovery.name
          ? RecoveryStep.reset
          : RecoveryStep.expired;
    } catch (_) {
      value = RecoveryStep.expired;
    }
  }

  Future<void> update(String password) async {
    if (value != RecoveryStep.reset || _client.auth.currentSession == null) {
      throw StateError('Recovery required');
    }
    await _client.auth.updateUser(UserAttributes(password: password));
    value = RecoveryStep.complete;
    await _clear();
  }

  Future<void> _clear() async {
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // The recovery client has no persistent session or automatic refresh.
    }
  }

  void close() {
    if (value == RecoveryStep.reset) {
      _clear();
    }
    value = RecoveryStep.idle;
  }
}
