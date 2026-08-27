import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/salesman.dart';
import 'supabase_service.dart';

/// Service responsible for authentication and profile retrieval in New Yummy.
class AuthService {
  SupabaseClient? get _client =>
      SupabaseService.isInitialized ? SupabaseService.client : null;

  /// Stream of authentication state changes.
  Stream<AuthState> get authStateChanges =>
      _client?.auth.onAuthStateChange ?? const Stream.empty();

  /// Current authenticated user (null if not logged in).
  User? get currentUser => SupabaseService.currentUser;

  /// Current session.
  Session? get currentSession => SupabaseService.currentSession;

  /// Sign in with email and password with user-friendly error translation.
  Future<AuthResponse> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      throw 'Supabase is not initialized. Please check configuration.';
    }

    try {
      final response = await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      return response;
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('invalid login credentials') ||
          e.message.toLowerCase().contains('invalid_credentials')) {
        throw 'Invalid email or password.';
      } else if (e.message.toLowerCase().contains('email not confirmed')) {
        throw 'Email not confirmed. Please check your inbox.';
      }
      throw e.message;
    } catch (e) {
      final errorStr = e.toString().toLowerCase();
      if (errorStr.contains('socketexception') ||
          errorStr.contains('failed host lookup') ||
          errorStr.contains('network') ||
          errorStr.contains('clientexception')) {
        throw 'Unable to connect. Please check your internet connection.';
      }
      throw 'Something went wrong. Please try again.';
    }
  }

  /// Sign out current user.
  Future<void> signOut() async {
    final client = _client;
    if (client == null) return;

    try {
      await client.auth.signOut();
    } catch (e) {
      throw 'Failed to sign out. Please try again.';
    }
  }

  /// Fetch the profile data (role, full_name, is_active) for the current user.
  Future<ProfileModel?> getCurrentUserProfile() async {
    final client = _client;
    final user = currentUser;
    if (client == null || user == null) return null;

    try {
      final data = await client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (data == null) return null;
      return ProfileModel.fromJson(data);
    } catch (e) {
      return null;
    }
  }
}
