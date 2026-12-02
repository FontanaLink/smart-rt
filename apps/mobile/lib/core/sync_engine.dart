import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lifecycle-aware Auto-Synchronize Engine for SMART RT:
/// 1. Subscribes to Supabase Realtime filtered by rt_id ONLY while app is foregrounded
///    (conserves 200 concurrent connection Free-Tier quota).
/// 2. Runs Delta Sync RPC (`get_rt_delta_sync`) on startup & resume so offline changes
///    catch up instantly with minimal bandwidth.
/// 3. Persists last snapshot locally so warga can still read data when offline.
class RtSyncEngine with WidgetsBindingObserver {
  final SupabaseClient client;
  final String rtId;
  final void Function(Map<String, dynamic> deltaPayload) onDeltaApplied;

  RealtimeChannel? _channel;
  static const _lastSyncKey = 'smart_rt_last_sync_iso';
  static const _cacheKey = 'smart_rt_cached_snapshot';

  RtSyncEngine({
    required this.client,
    required this.rtId,
    required this.onDeltaApplied,
  });

  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    await _loadCachedSnapshot();
    await runDeltaSync();
    _subscribeRealtime();
  }

  Future<void> stop() async {
    WidgetsBinding.instance.removeObserver(this);
    await _unsubscribeRealtime();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      runDeltaSync();
      _subscribeRealtime();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _unsubscribeRealtime();
    }
  }

  Future<void> _loadCachedSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        onDeltaApplied(decoded);
      } catch (_) {}
    }
  }

  Future<void> runDeltaSync() async {
    final prefs = await SharedPreferences.getInstance();
    final since = prefs.getString(_lastSyncKey) ?? '1970-01-01T00:00:00Z';

    final res = await client.rpc(
      'get_rt_delta_sync',
      params: {'p_since': since},
    );

    if (res is Map<String, dynamic> && !res.containsKey('error')) {
      onDeltaApplied(res);
      if (res['server_time'] is String) {
        await prefs.setString(_lastSyncKey, res['server_time'] as String);
      }
      await prefs.setString(_cacheKey, jsonEncode(res));
    }
  }

  void _subscribeRealtime() {
    if (_channel != null) return;
    final ch = client.channel('rt_live_$rtId');
    const tables = [
      'announcements',
      'dues_bills',
      'dues_payments',
      'cash_ledger',
      'letter_requests',
      'citizen_reports',
    ];

    for (final tbl in tables) {
      ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: tbl,
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'rt_id',
          value: rtId,
        ),
        callback: (_) {
          // Trigger fast delta sync whenever any warga/pengurus updates data
          runDeltaSync();
        },
      );
    }

    ch.subscribe();
    _channel = ch;
  }

  Future<void> _unsubscribeRealtime() async {
    if (_channel != null) {
      await client.removeChannel(_channel!);
      _channel = null;
    }
  }
}
