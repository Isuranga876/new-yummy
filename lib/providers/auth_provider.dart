import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/salesman.dart';
import '../services/auth_service.dart';
import '../services/supabase_service.dart';

enum AuthStatus { initial, authenticated, unauthenticated, inactive }

/// State management provider for authentication and role resolution.
class AuthProvider extends ChangeNotifier {
  final AuthService _authService;

  AuthStatus _status = AuthStatus.initial;
  ProfileModel? _currentProfile;
  bool _isLoading = false;
  String? _errorMessage;

  AuthProvider({AuthService? authService})
    : _authService = authService ?? AuthService();

  // Getters
  AuthStatus get status => _status;
  ProfileModel? get currentProfile => _currentProfile;
  User? get currentUser => _authService.currentUser;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  bool get isAuthenticated =>
      _status == AuthStatus.authenticated && _currentProfile != null;
  bool get isAdmin => _currentProfile?.isAdmin ?? false;
  bool get isSalesman => _currentProfile?.isSalesman ?? false;

  /// Initializes authentication state on app launch.
  Future<void> initialize() async {
    if (!SupabaseService.isInitialized) {
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      return;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final user = _authService.currentUser;
      if (user != null) {
        final profile = await _authService.getCurrentUserProfile();
        if (profile != null && profile.isActive) {
          _currentProfile = profile;
          _status = AuthStatus.authenticated;
          _errorMessage = null;
        } else if (profile != null && !profile.isActive) {
          await _authService.signOut();
          _currentProfile = null;
          _status = AuthStatus.inactive;
          _errorMessage =
              'Your account is inactive. Please contact the administrator.';
        } else {
          // Profile not found or network failure
          _currentProfile = null;
          _status = AuthStatus.unauthenticated;
        }
      } else {
        _currentProfile = null;
        _status = AuthStatus.unauthenticated;
      }
    } catch (e) {
      _status = AuthStatus.unauthenticated;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Logs in user with email and password, verifying active profile and role.
  Future<bool> login({required String email, required String password}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authService.signInWithEmailPassword(
        email: email,
        password: password,
      );

      final profile = await _authService.getCurrentUserProfile();
      if (profile == null) {
        await _authService.signOut();
        throw 'User profile not found. Please contact administrator.';
      }

      if (!profile.isActive) {
        await _authService.signOut();
        _status = AuthStatus.inactive;
        _errorMessage =
            'Your account is inactive. Please contact the administrator.';
        _isLoading = false;
        notifyListeners();
        return false;
      }

      _currentProfile = profile;
      _status = AuthStatus.authenticated;
      _errorMessage = null;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _status = AuthStatus.unauthenticated;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Signs out the current user and clears session state.
  Future<void> logout() async {
    _isLoading = true;
    notifyListeners();

    try {
      await _authService.signOut();
    } catch (_) {
      // Ignore errors on sign out to ensure client state is cleared
    } finally {
      _currentProfile = null;
      _status = AuthStatus.unauthenticated;
      _errorMessage = null;
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Clears any transient error messages.
  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }
}
