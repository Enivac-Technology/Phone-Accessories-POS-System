import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/admin/admin_shell.dart';
import 'screens/auth/firebase_setup_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/cashier/cashier_shell.dart';
import 'screens/service/service_shell.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseReady = false;
  String? initError;

  try {
    final options = DefaultFirebaseOptions.currentPlatform;
    if (options.projectId == 'YOUR_PROJECT_ID') {
      firebaseReady = false;
    } else {
      await Firebase.initializeApp(options: options);
      firebaseReady = true;
    }
  } catch (e) {
    firebaseReady = false;
    initError = e.toString();
  }

  runApp(PhoneAccessoriesPosApp(
    firebaseReady: firebaseReady,
    initError: initError,
  ));
}

class PhoneAccessoriesPosApp extends StatelessWidget {
  final bool firebaseReady;
  final String? initError;

  const PhoneAccessoriesPosApp({
    super.key,
    required this.firebaseReady,
    this.initError,
  });

  @override
  Widget build(BuildContext context) {
    if (!firebaseReady) {
      return MaterialApp(
        title: 'Tecno Mobile',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: FirebaseSetupScreen(errorMessage: initError),
      );
    }

    return MultiProvider(
      providers: [
        Provider<AuthService>(create: (_) => AuthService()),
        Provider<FirestoreService>(create: (_) => FirestoreService()),
        ChangeNotifierProvider<AuthProvider>(
          create: (ctx) => AuthProvider(ctx.read<AuthService>()),
        ),
        ChangeNotifierProvider<CartProvider>(
          create: (_) => CartProvider(),
        ),
        ChangeNotifierProvider<SettingsProvider>(
          create: (_) => SettingsProvider(),
        ),
      ],
      child: MaterialApp(
        title: 'Tecno Mobile',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const _AuthGate(),
      ),
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  /// Allows an Admin user to temporarily switch into the Cashier POS view.
  bool _adminViewingCashier = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (auth.isInitializing) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    final user = auth.user;
    if (user == null) {
      _adminViewingCashier = false;
      return const LoginScreen();
    }

    if (user.isAdmin) {
      if (_adminViewingCashier) {
        return CashierShell(
          onSwitchToAdmin: () => setState(() => _adminViewingCashier = false),
        );
      }
      return AdminShell(
        onSwitchToCashier: () => setState(() => _adminViewingCashier = true),
      );
    }

    if (user.isService) {
      return const ServiceShell();
    }

    return const CashierShell();
  }
}
