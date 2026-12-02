import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppUpdateInfo {
  final bool hasUpdate;
  final bool forceUpdate;
  final String latestVersion;
  final String downloadUrl;
  final String releaseNotes;

  const AppUpdateInfo({
    required this.hasUpdate,
    required this.forceUpdate,
    required this.latestVersion,
    required this.downloadUrl,
    required this.releaseNotes,
  });
}

class AppVersionChecker {
  static int _compareSemver(String a, String b) {
    final pa = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final pb = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  static Future<AppUpdateInfo?> check(SupabaseClient client) async {
    try {
      final pkg = await PackageInfo.fromPlatform();
      final row = await client
          .from('app_config')
          .select()
          .eq('id', 'default')
          .maybeSingle();
      if (row == null) return null;

      final latest = (row['latest_version'] ?? '1.0.0').toString();
      final minVer = (row['min_supported_version'] ?? '1.0.0').toString();
      final hasUpdate = _compareSemver(pkg.version, latest) < 0;
      final force = (row['force_update'] == true) ||
          _compareSemver(pkg.version, minVer) < 0;

      return AppUpdateInfo(
        hasUpdate: hasUpdate,
        forceUpdate: force,
        latestVersion: latest,
        downloadUrl: (row['apk_download_url'] ?? '').toString(),
        releaseNotes: (row['release_notes'] ?? '').toString(),
      );
    } catch (_) {
      return null;
    }
  }
}
