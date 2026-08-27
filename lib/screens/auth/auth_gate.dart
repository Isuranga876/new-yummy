import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../widgets/app_loading.dart';
import '../admin/admin_dashboard_screen.dart';
import '../salesman/salesman_dashboard_screen.dart';
import 'login_screen.dart';

/// Root gate determining whether to display Login, Admin Dashboard, or Salesman Dashboard.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    // 1. Checking initial authentication state
    if (authProvider.status == AuthStatus.initial) {
      return const Scaffold(body: AppLoading(message: 'Starting New Yummy...'));
    }

    // 2. Authenticated: Navigate according to profile role
    if (authProvider.isAuthenticated) {
      if (authProvider.isAdmin) {
        return const AdminDashboardScreen();
      } else if (authProvider.isSalesman) {
        return const SalesmanDashboardScreen();
      }
    }

    // 3. Unauthenticated / Logged Out / Inactive Account
    return const LoginScreen();
  }
}
