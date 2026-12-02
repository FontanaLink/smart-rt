import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lifecycle-aware Auto-Synchronize Engine for SMART RT:
/// 1. Subscribes to Supabase Realtime filtered by rt_id ONLY while app is foregrounded
///    (conserves 200 concurrent connection Free-Tier quota).
/// 2. Runs Delta Sync RPC (`get_rt_delta_sync`) on startup & resume so offline changes
///    catch up instantly with minimal bandwidth.
/// 3. Persists last full snapshot locally (encrypted) so warga can still read data when offline.
class RtSyncEngine with WidgetsBindingObserver {
  final SupabaseClient client;
  final String rtId;
  final void Function(Map<String, dynamic> deltaPayload) onDeltaApplied;

  RealtimeChannel? _channel;
  static const _lastSyncKey = 'smart_rt_last_sync_iso';
  static const _cacheKey = 'smart_rt_cached_snapshot';
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  // In-memory full snapshot (merged from cache + deltas)
  Map<String, dynamic>? _cachedSnapshot;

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
    try {
      final raw = await _secureStorage.read(key: _cacheKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        _cachedSnapshot = decoded;
        onDeltaApplied(decoded);
      }
    } catch (_) {
      // Ignore cache read errors; will fetch fresh from server
    }
  }

  Future<void> runDeltaSync() async {
    final since = await _secureStorage.read(key: _lastSyncKey) ??
        '1970-01-01T00:00:00Z';

    final res = await client.rpc(
      'get_rt_delta_sync',
      params: {'p_since': since},
    );

    if (res is Map<String, dynamic> && !res.containsKey('error')) {
      // Merge delta with existing cached snapshot to produce full snapshot
      final merged = _mergeSnapshot(_cachedSnapshot, res);
      _cachedSnapshot = merged;

      // Notify UI with full snapshot (not delta)
      onDeltaApplied(merged);

      // Persist server_time and full snapshot securely
      if (res['server_time'] is String) {
        await _secureStorage.write(
          key: _lastSyncKey,
          value: res['server_time'] as String,
        );
      }
      await _secureStorage.write(
        key: _cacheKey,
        value: jsonEncode(merged),
      );
    }
  }

  /// Merges a delta payload into the current full snapshot.
  /// For each table key present in delta, upserts rows by 'id'.
  Map<String, dynamic> _mergeSnapshot(
    Map<String, dynamic>? current,
    Map<String, dynamic> delta,
  ) {
    final result = <String, dynamic>{...?current};

    delta.forEach((table, rows) {
      if (table == 'server_time') {
        result[table] = rows;
        return;
      }
      if (rows is! List) return;

      final existingRows = <String, Map<String, dynamic>>{};
      final currentList = result[table];
      if (currentList is List) {
        for (final row in currentList) {
          if (row is Map<String, dynamic> && row['id'] != null) {
            existingRows[row['id'] as String] = row;
          }
        }
      }

      for (final row in rows) {
        if (row is Map<String, dynamic> && row['id'] != null) {
          existingRows[row['id'] as String] = row;
        }
      }

      result[table] = existingRows.values.toList();
    });

    return result;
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