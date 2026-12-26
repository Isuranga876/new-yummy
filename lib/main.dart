import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/auth_provider.dart';
import 'providers/outstanding_provider.dart';
import 'providers/product_provider.dart';
import 'providers/sale_provider.dart';
import 'providers/shop_provider.dart';
import 'providers/stock_provider.dart';
import 'screens/auth/auth_gate.dart';
import 'services/supabase_service.dart';
import 'services/password_recovery.dart';
import 'screens/auth/recovery_screen.dart';
import 'utils/app_constants.dart';
import 'utils/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Supabase backend
  try {
    await SupabaseService.initialize();
  } catch (e) {
    debugPrint('Supabase initialization warning: $e');
  }

  PasswordRecovery.instance.listenForLinks();
  runApp(const NewYummyApp());
}

class NewYummyApp extends StatelessWidget {
  const NewYummyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider()..initialize(),
        ),
        ChangeNotifierProvider<ProductProvider>(
          create: (_) => ProductProvider(),
        ),
        ChangeNotifierProvider<StockProvider>(create: (_) => StockProvider()),
        ChangeNotifierProvider<ShopProvider>(create: (_) => ShopProvider()),
        ChangeNotifierProvider<SaleProvider>(create: (_) => SaleProvider()),
        ChangeNotifierProvider<OutstandingProvider>(
          create: (_) => OutstandingProvider(),
        ),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: ValueListenableBuilder<RecoveryStep>(
          valueListenable: PasswordRecovery.instance,
          builder: (_, step, child) => step == RecoveryStep.idle
              ? const AuthGate()
              : RecoveryScreen(PasswordRecovery.instance, key: ValueKey(step)),
        ),
      ),
    );
  }
}
