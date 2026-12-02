import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/sync_engine.dart';

class Announcement {
  final String id;
  final String rtId;
  final String title;
  final String body;
  final bool isPinned;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  const Announcement({
    required this.id,
    required this.rtId,
    required this.title,
    required this.body,
    required this.isPinned,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  factory Announcement.fromMap(Map<String, dynamic> map) {
    return Announcement(
      id: map['id'] as String,
      rtId: map['rt_id'] as String,
      title: map['title'] as String,
      body: map['body'] as String? ?? '',
      isPinned: map['is_pinned'] as bool? ?? false,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
      deletedAt: map['deleted_at'] != null
          ? DateTime.tryParse(map['deleted_at'] as String)
          : null,
    );
  }
}

class SyncState {
  final List<Announcement> announcements;
  final bool isSyncing;
  final DateTime? lastSyncAt;
  final String? error;

  const SyncState({
    this.announcements = const [],
    this.isSyncing = false,
    this.lastSyncAt,
    this.error,
  });

  // Sentinel object to distinguish "not provided" from "explicitly null"
  static const _unset = Object();

  SyncState copyWith({
    List<Announcement>? announcements,
    bool? isSyncing,
    Object? lastSyncAt = _unset,
    Object? error = _unset,
  }) {
    return SyncState(
      announcements: announcements ?? this.announcements,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncAt: identical(lastSyncAt, _unset)
          ? this.lastSyncAt
          : lastSyncAt as DateTime?,
      error: identical(error, _unset) ? this.error : error as String?,
    );
  }
}

class SyncNotifier extends StateNotifier<SyncState> {
  final String rtId;
  late final RtSyncEngine _engine;
  final SupabaseClient _client = Supabase.instance.client;

  SyncNotifier(this.rtId) : super(const SyncState(isSyncing: true)) {
    _engine = RtSyncEngine(
      client: _client,
      rtId: rtId,
      onDeltaApplied: _handleDelta,
    );
    _init();
  }

  Future<void> _init() async {
    try {
      await _engine.start();
      // _handleDelta will be called with cached snapshot and after delta sync,
      // which will set isSyncing false and update announcement list.
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        error: 'Gagal sinkronisasi: $e',
      );
    }
  }

  void _handleDelta(Map<String, dynamic> delta) {
    // Merge incoming delta with existing announcements (upsert by id)
    final existingMap = <String, Announcement>{
      for (final a in state.announcements) a.id: a,
    };

    final rawList = delta['announcements'] as List? ?? [];
    for (final raw in rawList) {
      if (raw is! Map<String, dynamic>) continue;
      final ann = Announcement.fromMap(raw);
      existingMap[ann.id] = ann; // upsert
    }

    final merged = existingMap.values
        .where((a) => a.deletedAt == null)
        .toList()
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return (b.createdAt ?? DateTime(0))
            .compareTo(a.createdAt ?? DateTime(0));
      });

    state = state.copyWith(
      announcements: merged,
      isSyncing: false,
      lastSyncAt: DateTime.now(),
      error: null, // explicitly clear error
    );
  }

  Future<void> refresh() async {
    state = state.copyWith(isSyncing: true, error: null);
    try {
      await _engine.runDeltaSync();
      // _handleDelta will be called and set isSyncing false
    } catch (e) {
      state = state.copyWith(isSyncing: false, error: 'Gagal refresh: $e');
    }
  }

  Future<void> createAnnouncement({
    required String title,
    required String body,
    bool isPinned = false,
  }) async {
    state = state.copyWith(isSyncing: true, error: null);
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) {
        throw Exception('User tidak terautentikasi');
      }
      await _client.from('announcements').insert({
        'rt_id': rtId,
        'title': title,
        'body': body,
        'is_pinned': isPinned,
        'created_by': userId,
      });
      await refresh();
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        error: 'Gagal membuat pengumuman: $e',
      );
    }
  }

  Future<void> togglePin(String announcementId, bool currentPinned) async {
    state = state.copyWith(isSyncing: true, error: null);
    try {
      await _client
          .from('announcements')
          .update({'is_pinned': !currentPinned})
          .eq('id', announcementId)
          .eq('rt_id', rtId);
      await refresh();
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        error: 'Gagal pin/unpin: $e',
      );
    }
  }

  @override
  void dispose() {
    _engine.stop();
    super.dispose();
  }
}

final syncStateProvider =
    StateNotifierProvider.family<SyncNotifier, SyncState, String>((ref, rtId) {
  return SyncNotifier(rtId);
});