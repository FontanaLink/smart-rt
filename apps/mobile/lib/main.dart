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

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SMART RT',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0F766E),
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0F766E),
        brightness: Brightness.dark,
      ),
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
    // Only subscribe to auth stream if Supabase is configured
    if (AppEnv.isConfigured) {
      _authStateStream = Supabase.instance.client.auth.onAuthStateChange;
    }
  }

  Future<UserProfile?> _fetchProfile(String userId) async {
    try {
      // 1. Fetch profile row
      final profile = await Supabase.instance.client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
      if (profile == null) return null;

      // 2. Fetch RT name from rt_units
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

      // 3. Build complete UserProfile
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
    // If Supabase is not configured, show setup screen instead of login
    if (!AppEnv.isConfigured) {
      return const SetupScreen();
    }

    return StreamBuilder<AuthState>(
      stream: _authStateStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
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
                body: Center(child: CircularProgressIndicator()),
              );
            }

            final profile = profileSnapshot.data;
            if (profile == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                Supabase.instance.client.auth.signOut();
              });
              return const Scaffold(
                body: Center(
                  child: Text('Profil tidak ditemukan. Silakan hubungi pengurus RT.'),
                ),
              );
            }

            // Route to appropriate home based on role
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

/// Screen shown when Supabase environment variables are not configured.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 24),
                Text(
                  'Mode Setup',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Aplikasi belum dikonfigurasi dengan Supabase.\n'
                  'Tambahkan --dart-define=SUPABASE_URL=... dan '
                  '--dart-define=SUPABASE_ANON_KEY=... saat menjalankan aplikasi.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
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