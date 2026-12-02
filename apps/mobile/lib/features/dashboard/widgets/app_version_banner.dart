import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/app_version_checker.dart';
import '../../../core/env.dart';

/// Auto-update banner that checks `app_config.latest_version` against the
/// installed package version and surfaces a native banner on the beranda.
///
/// - Non-force updates are dismissible.
/// - Force updates (or `< min_supported_version`) cannot be dismissed.
/// - The download link is copied to the clipboard so no external URL launcher
///   dependency is required, and the warga can paste it into a browser.
class AppVersionBanner extends StatefulWidget {
  const AppVersionBanner({super.key});

  @override
  State<AppVersionBanner> createState() => _AppVersionBannerState();
}

class _AppVersionBannerState extends State<AppVersionBanner> {
  AppUpdateInfo? _info;
  bool _dismissed = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!AppEnv.isConfigured) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final info = await AppVersionChecker.check(Supabase.instance.client);
    if (!mounted) return;
    setState(() {
      _info = info;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SizedBox.shrink();
    final info = _info;
    if (info == null || !info.hasUpdate) return const SizedBox.shrink();
    if (_dismissed && !info.forceUpdate) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;

    return Card(
      color: scheme.tertiaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.system_update, color: scheme.onTertiaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    info.forceUpdate
                        ? 'Pembaruan Wajib Tersedia'
                        : 'Pembaruan Tersedia',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: scheme.onTertiaryContainer,
                    ),
                  ),
                ),
                if (!info.forceUpdate)
                  SizedBox(
                    height: 32,
                    width: 32,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: 'Tutup',
                      icon: Icon(Icons.close, color: scheme.onTertiaryContainer),
                      onPressed: () => setState(() => _dismissed = true),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Versi terbaru tersedia: v${info.latestVersion}',
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
            if (info.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                info.releaseNotes,
                style: TextStyle(
                  color: scheme.onTertiaryContainer.withValues(alpha: 0.8),
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () => _showUpdateSheet(context, info),
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Perbarui'),
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.onTertiaryContainer,
                  foregroundColor: scheme.tertiaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showUpdateSheet(BuildContext context, AppUpdateInfo info) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.system_update,
              size: 48,
              color: Theme.of(ctx).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              'Perbarui SMART RT',
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Versi terbaru: v${info.latestVersion}',
              textAlign: TextAlign.center,
            ),
            if (info.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  info.releaseNotes,
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (info.downloadUrl.isNotEmpty)
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: info.downloadUrl),
                  );
                  if (!ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Tautan unduhan disalin. Tempelkan di browser untuk mengunduh APK.',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.link),
                label: const Text('Salin Tautan Unduhan'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Belum ada tautan unduhan tersedia. Hubungi pengurus RT untuk detail pembaruan.',
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      ),
    );
  }
}