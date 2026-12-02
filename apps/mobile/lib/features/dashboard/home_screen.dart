import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/env.dart';
import '../profile/user_profile.dart';

class SmartRtHomeScreen extends StatefulWidget {
  final UserProfile profile;

  const SmartRtHomeScreen({super.key, required this.profile});

  @override
  State<SmartRtHomeScreen> createState() => _SmartRtHomeScreenState();
}

class _SmartRtHomeScreenState extends State<SmartRtHomeScreen> {
  int _tabIndex = 0;

  // Navigation destinations based on role
  List<NavigationDestination> get _destinations {
    final items = [
      const NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home),
        label: 'Beranda',
      ),
      const NavigationDestination(
        icon: Icon(Icons.account_balance_wallet_outlined),
        selectedIcon: Icon(Icons.account_balance_wallet),
        label: 'Iuran & Kas',
      ),
      const NavigationDestination(
        icon: Icon(Icons.description_outlined),
        selectedIcon: Icon(Icons.description),
        label: 'Surat',
      ),
      const NavigationDestination(
        icon: Icon(Icons.report_problem_outlined),
        selectedIcon: Icon(Icons.report_problem),
        label: 'Laporan',
      ),
    ];

    // All roles access all tabs; pengurus may see additional tabs later
    return items;
  }

  Future<void> _logout() async {
    if (AppEnv.isConfigured) {
      await Supabase.instance.client.auth.signOut();
    }
    // Auth state listener in main.dart will navigate to login or setup
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SMART RT'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Chip(
              avatar: Icon(
                AppEnv.isConfigured ? Icons.cloud_done : Icons.cloud_off,
                size: 16,
              ),
              label: Text(
                AppEnv.isConfigured ? 'Auto-Sync Aktif' : 'Mode Setup',
              ),
            ),
          ),
          if (AppEnv.isConfigured)
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Keluar',
              onPressed: _logout,
            ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _buildBeranda(),
          _buildIuranKas(),
          _buildSurat(),
          _buildLaporan(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: _destinations,
      ),
    );
  }

  Widget _buildBeranda() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Profil Pengguna'),
              subtitle: Text('Peran: ${widget.profile.role}\nRT: ${widget.profile.rtId}'),
              isThreeLine: true,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Sinkronisasi Real-Time & Offline-First'),
              subtitle: Text(
                AppEnv.isConfigured
                    ? 'Terhubung ke Supabase Realtime + Delta Sync.'
                    : 'Jalankan dengan --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... untuk mengaktifkan Auto-Sync.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Card(
            child: ListTile(
              leading: Icon(Icons.campaign_outlined),
              title: Text('Modul MVP Siap Kembang'),
              subtitle: Text('Pengumuman Real-Time, Transparansi Kas RT, Iuran Bulanan, Surat Pengantar, & Aduan Warga.'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIuranKas() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: const Text('Iuran Bulanan'),
              subtitle: const Text('Status iuran per KK dan riwayat pembayaran'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long),
              title: const Text('Transparansi Kas RT'),
              subtitle: const Text('Saldo kas terakhir dan mutasi transaksi'),
            ),
          ),
          if (widget.profile.isPengurus) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.verified_user),
                title: const Text('Verifikasi Pembayaran'),
                subtitle: const Text('Setujui atau tolak bukti transfer warga'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSurat() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Pengajuan Surat Pengantar'),
              subtitle: const Text('Ajukan surat pengantar RT/RW'),
            ),
          ),
          if (widget.profile.isPengurus) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: const Text('Proses Pengajuan'),
                subtitle: const Text('Setujui, tolak, atau terbitkan nomor surat'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLaporan() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.report_problem_outlined),
              title: const Text('Aduan Warga'),
              subtitle: const Text('Laporkan masalah atau usulan perbaikan'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.track_changes),
              title: const Text('Status Penanganan'),
              subtitle: const Text('Pantau status aduan Anda'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pengurus dashboard extends the home screen with additional capabilities.
/// Currently reuses SmartRtHomeScreen but can be expanded later.
class PengurusHomeScreen extends SmartRtHomeScreen {
  const PengurusHomeScreen({super.key, required super.profile});
}