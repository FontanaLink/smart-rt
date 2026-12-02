import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/env.dart';
import '../profile/user_profile.dart';
import 'providers/sync_provider.dart';
import 'widgets/announcement_form_sheet.dart';

class SmartRtHomeScreen extends ConsumerStatefulWidget {
  final UserProfile profile;

  const SmartRtHomeScreen({super.key, required this.profile});

  @override
  ConsumerState<SmartRtHomeScreen> createState() => _SmartRtHomeScreenState();
}

class _SmartRtHomeScreenState extends ConsumerState<SmartRtHomeScreen> {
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

  // ----- Beranda -----
  Widget _buildBeranda() {
    if (!AppEnv.isConfigured) {
      return _buildSetupCard();
    }

    final syncState = ref.watch(syncStateProvider(widget.profile.rtId));
    final canManage = widget.profile.canManageAnnouncements;

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(syncStateProvider(widget.profile.rtId).notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          // Sync status indicator
          Card(
            child: ListTile(
              leading: Icon(
                syncState.isSyncing ? Icons.sync : Icons.check_circle_outline,
                color: syncState.error != null
                    ? Theme.of(context).colorScheme.error
                    : null,
              ),
              title: Text(
                syncState.isSyncing ? 'Menyinkronkan...' : 'Sinkronisasi',
              ),
              subtitle: Text(
                syncState.error != null
                    ? syncState.error!
                    : syncState.lastSyncAt != null
                        ? 'Terakhir: ${syncState.lastSyncAt!.toLocal().toString()}'
                        : 'Belum ada sinkronisasi',
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Create announcement button for authorized roles
          if (canManage) ...[
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _showCreateAnnouncementSheet,
                icon: const Icon(Icons.add),
                label: const Text('Buat Pengumuman'),
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Announcement list or empty state
          if (syncState.announcements.isEmpty) ...[
            const SizedBox(height: 40),
            Center(
              child: Text(
                'Belum ada pengumuman.',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ] else ...[
            ...syncState.announcements
                .map((ann) => _buildAnnouncementTile(ann, canManage)),
          ],
        ],
      ),
    );
  }

  Widget _buildSetupCard() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.cloud_off),
          title: const Text('Mode Setup'),
          subtitle: const Text(
            'Jalankan dengan --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... untuk mengaktifkan Auto-Sync.',
          ),
        ),
      ),
    );
  }

  Widget _buildAnnouncementTile(Announcement ann, bool canManage) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          ann.isPinned ? Icons.push_pin : Icons.campaign_outlined,
          color: ann.isPinned ? Theme.of(context).colorScheme.primary : null,
        ),
        title: Text(ann.title),
        subtitle: Text(
          ann.body,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: canManage
            ? IconButton(
                icon: Icon(
                  ann.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                ),
                tooltip: ann.isPinned ? 'Lepas pin' : 'Pin',
                onPressed: () {
                  ref
                      .read(syncStateProvider(widget.profile.rtId).notifier)
                      .togglePin(ann.id, ann.isPinned);
                },
              )
            : null,
      ),
    );
  }

  void _showCreateAnnouncementSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => AnnouncementFormSheet(
        onSubmit: ({
          required String title,
          required String body,
          required bool isPinned,
        }) async {
          await ref
              .read(syncStateProvider(widget.profile.rtId).notifier)
              .createAnnouncement(
                title: title,
                body: body,
                isPinned: isPinned,
              );
        },
      ),
    );
  }

  // ----- Iuran & Kas -----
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

  // ----- Surat -----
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

  // ----- Laporan -----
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