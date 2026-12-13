import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';

import 'constants.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/locked_screen.dart';
import 'screens/moderator_screen.dart';
import 'screens/onboarding_safety_screen.dart';
import 'screens/parent_panel_screen.dart';
import 'screens/pending_screen.dart';
import 'services/auth_service.dart';
import 'services/usage_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const TayfaApp());
}

class TayfaApp extends StatelessWidget {
  const TayfaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tayfa',
      debugShowCheckedModeBanner: false,
      theme: buildTayfaTheme(),
      home: const RootGate(),
    );
  }
}

ThemeData buildTayfaTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: TayfaColors.primary,
    primary: TayfaColors.primary,
    secondary: TayfaColors.secondary,
    surface: Colors.white,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: TayfaColors.cloud,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: TayfaColors.ink,
      titleTextStyle: TextStyle(
        color: TayfaColors.ink,
        fontSize: 19,
        fontWeight: FontWeight.w800,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.black.withValues(alpha: .08)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.black.withValues(alpha: .08)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: TayfaColors.primary, width: 2),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      margin: EdgeInsets.zero,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

/// Oturum + rol + duruma göre ilk ekranı belirler.
class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  @override
  void initState() {
    super.initState();
    UsageService.instance.start();
  }

  @override
  void dispose() {
    UsageService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: AuthService.instance.authState,
      builder: (context, authSnap) {
        if (authSnap.connectionState == ConnectionState.waiting) {
          return const _Splash();
        }
        final user = authSnap.data;
        if (user == null) return const AuthScreen();

        return StreamBuilder(
          stream: AuthService.instance.watchProfile(user.uid),
          builder: (context, profSnap) {
            if (!profSnap.hasData) return const _Splash();
            final profile = profSnap.data;

            if (profile == null) {
              // Kayıt yarıda kalmış — yeniden giriş
              return const AuthScreen();
            }

            if (profile.isModerator) return const ModeratorScreen();
            if (profile.isParent) return const ParentPanelScreen();

            if (profile.isArchived) {
              return const LockedScreen(
                title: 'Hesabın arşivlendi',
                message:
                    'Tayfa 14-16 yaş için tasarlandı. 17 yaşına girdiğin için hesabın arşivlendi. '
                    'Verilerinin silinmesini ebeveynin panelden talep edebilir.',
                icon: Icons.cake_outlined,
              );
            }
            if (profile.isSuspended) {
              return const LockedScreen(
                title: 'Hesap askıya alındı',
                message:
                    'Hesabın güvenlik incelemesi nedeniyle geçici olarak askıya alındı. '
                    'Ebeveynin panelden durumu görebilir.',
                icon: Icons.gpp_maybe_outlined,
              );
            }
            if (!profile.parentApproved) return const PendingScreen();

            if (!profile.safetyIntroSeen) return const OnboardingSafetyScreen();

            return const HomeScreen();
          },
        );
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: TayfaColors.gradient,
          ),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('👋', style: TextStyle(fontSize: 64)),
              SizedBox(height: 16),
              Text(
                'Tayfa',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
              ),
              SizedBox(height: 24),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
