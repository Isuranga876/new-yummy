import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_constants.dart';

/// Central access point for Supabase services across the New Yummy app.
/// Keeps client access simple, safe, and accessible.
class SupabaseService {
  // Global Supabase client instance
  static SupabaseClient get client => Supabase.instance.client;

  /// Initializes Supabase during app startup.
  static Future<void> initialize() async {
    try {
      await Supabase.initialize(
        authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
        url: AppConstants.supabaseUrl,
        // ignore: deprecated_member_use
        anonKey: AppConstants.supabaseAnonKey,
      );
      debugPrint('Supabase initialized successfully.');
    } catch (e) {
      debugPrint('Error initializing Supabase: $e');
      rethrow;
    }
  }

  /// Returns whether Supabase has been initialized.
  static bool get isInitialized {
    try {
      return Supabase.instance.isInitialized;
    } catch (_) {
      return false;
    }
  }

  /// Tests the connection to the Supabase backend by performing a safe read query.
  /// Returns true if reachable, false otherwise.
  static Future<bool> testConnection() async {
    try {
      if (!isInitialized) return false;
      // Safe, read-only query on products table with limit 1
      await client.from('products').select('id').limit(1);
      return true;
    } catch (e) {
      debugPrint('Supabase connection test notice: $e');
      return false;
    }
  }

  /// Current authenticated user (null if not logged in or not initialized).
  static User? get currentUser =>
      isInitialized ? client.auth.currentUser : null;

  /// Current active session (null if not logged in or not initialized).
  static Session? get currentSession =>
      isInitialized ? client.auth.currentSession : null;
}
