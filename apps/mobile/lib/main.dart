import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/env.dart';
import 'features/auth/login_screen.dart';
import 'features/dashboard/home_screen.dart';
import 'features/profile/user_profile.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (AppEnv.isConfigured) {
    await Supabase.initialize(
      url: AppEnv.supabaseUrl,
      anonKey: AppEnv.supabaseAnonKey,
    );
  }

  runApp(const ProviderScope(child: SmartRtApp()));
}

class SmartRtApp extends StatelessWidget {
  const SmartRtApp({super.key});

  // Custom dark color scheme
  ColorScheme _buildDarkColorScheme() {
    final base = ColorScheme.fromSeed(
      seedColor: const Color(0xFF00E5FF),
      brightness: Brightness.dark,
    );
    return base.copyWith(
      primary: const Color(0xFF00E5FF),
      secondary: const Color(0xFF00FFA3),
      background: const Color(0xFF090D16),
      surface: const Color(0xFF121826),
      onPrimary: Colors.black,
      onSecondary: Colors.black,
      onBackground: Colors.white,
      onSurface: Colors.white,
    );
  }

  ThemeData _buildDarkTheme() {
    final scheme = _buildDarkColorScheme();
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.background,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: scheme.primary,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: IconThemeData(color: scheme.primary),
      ),
      cardTheme: CardTheme(
        color: scheme.surface.withValues(alpha: 0.7),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: scheme.primary.withValues(alpha: 0.25),
            width: 1,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.04),
        labelStyle: const TextStyle(color: Colors.white70),
        prefixIconColor: scheme.primary.withValues(alpha: 0.8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: scheme.primary.withValues(alpha: 0.2),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: scheme.primary.withValues(alpha: 0.25),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF00FFA3), width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: Colors.black,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          side: BorderSide(
            color: scheme.primary.withValues(alpha: 0.5),
          ),
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surface.withValues(alpha: 0.6),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        labelStyle: const TextStyle(color: Colors.white),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface.withValues(alpha: 0.95),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface.withValues(alpha: 0.8),
        indicatorColor: scheme.primary.withValues(alpha: 0.15),
        height: 72,
      ),
      dividerColor: Colors.white.withValues(alpha: 0.1),
      dialogTheme: DialogTheme(
        backgroundColor: scheme.surface.withValues(alpha: 0.95),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: scheme.primary.withValues(alpha: 0.2),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SMART RT',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark, // Always dark
      theme: _buildDarkTheme(), // Use same dark theme for light fallback
      darkTheme: _buildDarkTheme(),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  Stream<AuthState>? _authStateStream;

  @override
  void initState() {
    super.initState();
    if (AppEnv.isConfigured) {
      _authStateStream = Supabase.instance.client.auth.onAuthStateChange;
    }
  }

  Future<UserProfile?> _fetchProfile(String userId) async {
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
      if (profile == null) return null;

      final rtId = profile['rt_id'] as String?;
      String? rtName;
      if (rtId != null && rtId.isNotEmpty) {
        final rtUnit = await Supabase.instance.client
            .from('rt_units')
            .select('name')
            .eq('id', rtId)
            .maybeSingle();
        rtName = rtUnit?['name'] as String?;
      }

      return UserProfile(
        id: profile['id'] as String,
        rtId: profile['rt_id'] as String,
        householdId: profile['household_id'] as String?,
        role: profile['role'] as String,
        fullName: profile['full_name'] as String?,
        rtName: rtName,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AppEnv.isConfigured) {
      return const SetupScreen();
    }

    return StreamBuilder<AuthState>(
      stream: _authStateStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFF00E5FF)),
            ),
          );
        }

        final session = snapshot.data?.session;
        if (session == null) {
          return const LoginScreen();
        }

        return FutureBuilder<UserProfile?>(
          future: _fetchProfile(session.user.id),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(color: Color(0xFF00E5FF)),
                ),
              );
            }

            final profile = profileSnapshot.data;
            if (profile == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                Supabase.instance.client.auth.signOut();
              });
              return const Scaffold(
                body: Center(
                  child: Text(
                    'Profil tidak ditemukan. Silakan hubungi pengurus RT.',
                    style: TextStyle(color: Color(0xFF00E5FF)),
                  ),
                ),
              );
            }

            if (profile.isPengurus) {
              return PengurusHomeScreen(profile: profile);
            } else {
              return SmartRtHomeScreen(profile: profile);
            }
          },
        );
      },
    );
  }
}

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090D16),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.construction,
                  size: 80,
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.8),
                ),
                const SizedBox(height: 24),
                Text(
                  'Mode Setup',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF00E5FF),
                      ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Aplikasi belum dikonfigurasi dengan Supabase.\n'
                  'Tambahkan --dart-define=SUPABASE_URL=... dan '
                  '--dart-define=SUPABASE_ANON_KEY=... saat menjalankan aplikasi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 24),
                const Icon(
                  Icons.cloud_off,
                  size: 48,
                  color: Colors.grey,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}