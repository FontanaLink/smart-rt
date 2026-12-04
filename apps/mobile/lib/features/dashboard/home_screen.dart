import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/env.dart';
import '../finance/finance_models.dart' show formatShortDate;
import '../finance/iuran_kas_tab.dart';
import '../letters/surat_tab.dart';
import '../profile/user_profile.dart';
import '../reports/laporan_tab.dart';
import 'providers/sync_provider.dart';
import 'widgets/announcement_form_sheet.dart';
import 'widgets/app_version_banner.dart';

class SmartRtHomeScreen extends ConsumerStatefulWidget {
  final UserProfile profile;

  const SmartRtHomeScreen({super.key, required this.profile});

  @override
  ConsumerState<SmartRtHomeScreen> createState() => _SmartRtHomeScreenState();
}

class _SmartRtHomeScreenState extends ConsumerState<SmartRtHomeScreen> {
  int _tabIndex = 0;

  List<NavigationDestination> get _destinations {
    return const [
      NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home),
        label: 'Beranda',
      ),
      NavigationDestination(
        icon: Icon(Icons.account_balance_wallet_outlined),
        selectedIcon: Icon(Icons.account_balance_wallet),
        label: 'Iuran & Kas',
      ),
      NavigationDestination(
        icon: Icon(Icons.description_outlined),
        selectedIcon: Icon(Icons.description),
        label: 'Surat',
      ),
      NavigationDestination(
        icon: Icon(Icons.report_problem_outlined),
        selectedIcon: Icon(Icons.report_problem),
        label: 'Laporan',
      ),
    ];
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
          SuratTab(profile: widget.profile),
          LaporanTab(profile: widget.profile),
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

    final openLetterCount =
        syncState.letters.where((l) => l.isPending).length;
    final openReportCount =
        syncState.reports.where((r) => r.isOpen).length;

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(syncStateProvider(widget.profile.rtId).notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          // Profile summary header with role badge
          _buildProfileHeader(),

          const SizedBox(height: 12),

          // Auto-update banner (only renders when update is available)
          const AppVersionBanner(),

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
                        ? 'Terakhir: ${formatShortDate(syncState.lastSyncAt)}'
                        : 'Belum ada sinkronisasi',
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Quick summary: pending letters & reports
          Row(
            children: [
              Expanded(
                child: _buildQuickSummary(
                  icon: Icons.description_outlined,
                  label: 'Surat Tertunda',
                  count: openLetterCount,
                  onTap: () => setState(() => _tabIndex = 2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildQuickSummary(
                  icon: Icons.report_problem_outlined,
                  label: 'Aduan Aktif',
                  count: openReportCount,
                  onTap: () => setState(() => _tabIndex = 3),
                ),
              ),
            ],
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

  // Profile header with name, RT, and role badge
  Widget _buildProfileHeader() {
    final profile = widget.profile;
    final theme = Theme.of(context);

    // Determine role badge color
    final roleColor = switch (profile.role) {
      'super_admin' => Colors.purple,
      'ketua_rt' => Colors.deepOrange,
      'bendahara' => Colors.cyanAccent,
      'sekretaris' => Colors.blue,
      _ => Colors.grey,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              child: profile.fullName != null && profile.fullName!.isNotEmpty
                  ? Text(
                      profile.fullName!.substring(0, 1).toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    )
                  : const Icon(Icons.person),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.fullName ?? 'Warga RT',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    profile.rtName != null
                        ? 'RT ${profile.rtId} - ${profile.rtName}'
                        : 'RT ${profile.rtId}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Role badge chip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: roleColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.badge_outlined,
                    size: 16,
                    color: roleColor.shade700,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    profile.roleLabel,
                    style: TextStyle(
                      color: roleColor.shade700,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickSummary({
    required IconData icon,
    required String label,
    required int count,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    Text(
                      '$count',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ),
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
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (ann.category.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12, right: 12),
                child: Icon(
                  Icons.label_outline,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          ann.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (ann.isPinned)
                        Icon(
                          Icons.push_pin,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ann.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (ann.category.isNotEmpty) ...[
                        Text(
                          ann.category,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        'Dipublikasikan: ${formatShortDate(ann.publishedAt ?? ann.createdAt)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (canManage)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      ann.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                      size: 20,
                    ),
                    tooltip: ann.isPinned ? 'Lepas pin' : 'Pin',
                    onPressed: () {
                      ref
                          .read(syncStateProvider(widget.profile.rtId).notifier)
                          .togglePin(ann.id, ann.isPinned);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    tooltip: 'Hapus',
                    onPressed: () => _confirmDeleteAnnouncement(ann),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAnnouncement(Announcement ann) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pengumuman'),
        content: Text(
          'Apakah Anda yakin ingin menghapus pengumuman "${ann.title}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await ref
            .read(syncStateProvider(widget.profile.rtId).notifier)
            .deleteAnnouncement(ann.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Pengumuman dihapus.')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal menghapus: $e')),
          );
        }
      }
    }
  }

  void _showCreateAnnouncementSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => AnnouncementFormSheet(
        onSubmit: ({
          required String title,
          required String body,
          required String category,
          required bool isPinned,
        }) async {
          await ref
              .read(syncStateProvider(widget.profile.rtId).notifier)
              .createAnnouncement(
                title: title,
                body: body,
                category: category,
                isPinned: isPinned,
              );
        },
      ),
    );
  }

  // ----- Iuran & Kas -----
  Widget _buildIuranKas() {
    return IuranKasTab(profile: widget.profile);
  }
}

/// Pengurus dashboard extends the home screen with additional capabilities.
/// Currently reuses SmartRtHomeScreen but can be expanded later.
class PengurusHomeScreen extends SmartRtHomeScreen {
  const PengurusHomeScreen({super.key, required super.profile});
}

