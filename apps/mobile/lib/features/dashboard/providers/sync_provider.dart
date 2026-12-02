import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/image_compressor.dart';
import '../../../core/sync_engine.dart';
import '../../finance/finance_models.dart';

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
  final List<DuesBill> duesBills;
  final List<DuesPayment> duesPayments;
  final List<CashLedgerEntry> cashLedger;
  final bool isSyncing;
  final DateTime? lastSyncAt;
  final String? error;

  const SyncState({
    this.announcements = const [],
    this.duesBills = const [],
    this.duesPayments = const [],
    this.cashLedger = const [],
    this.isSyncing = false,
    this.lastSyncAt,
    this.error,
  });

  // Sentinel object to distinguish "not provided" from "explicitly null"
  static const _unset = Object();

  SyncState copyWith({
    List<Announcement>? announcements,
    List<DuesBill>? duesBills,
    List<DuesPayment>? duesPayments,
    List<CashLedgerEntry>? cashLedger,
    bool? isSyncing,
    Object? lastSyncAt = _unset,
    Object? error = _unset,
  }) {
    return SyncState(
      announcements: announcements ?? this.announcements,
      duesBills: duesBills ?? this.duesBills,
      duesPayments: duesPayments ?? this.duesPayments,
      cashLedger: cashLedger ?? this.cashLedger,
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
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        error: 'Gagal sinkronisasi: $e',
      );
    }
  }

  void _handleDelta(Map<String, dynamic> delta) {
    // 1. Announcements
    final existingAnn = <String, Announcement>{
      for (final a in state.announcements) a.id: a,
    };
    for (final raw in (delta['announcements'] as List? ?? [])) {
      if (raw is! Map<String, dynamic>) continue;
      final ann = Announcement.fromMap(raw);
      existingAnn[ann.id] = ann;
    }
    final mergedAnn = existingAnn.values
        .where((a) => a.deletedAt == null)
        .toList()
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return (b.createdAt ?? DateTime(0))
            .compareTo(a.createdAt ?? DateTime(0));
      });

    // 2. Dues Bills
    final existingBills = <String, DuesBill>{
      for (final b in state.duesBills) b.id: b,
    };
    for (final raw in (delta['dues_bills'] as List? ?? [])) {
      if (raw is! Map<String, dynamic>) continue;
      final bill = DuesBill.fromMap(raw);
      existingBills[bill.id] = bill;
    }
    final mergedBills = existingBills.values
        .where((b) => b.deletedAt == null)
        .toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0))
          .compareTo(a.createdAt ?? DateTime(0)));

    // 3. Dues Payments
    final existingPayments = <String, DuesPayment>{
      for (final p in state.duesPayments) p.id: p,
    };
    for (final raw in (delta['dues_payments'] as List? ?? [])) {
      if (raw is! Map<String, dynamic>) continue;
      final payment = DuesPayment.fromMap(raw);
      existingPayments[payment.id] = payment;
    }
    final mergedPayments = existingPayments.values
        .where((p) => p.deletedAt == null)
        .toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0))
          .compareTo(a.createdAt ?? DateTime(0)));

    // 4. Cash Ledger
    final existingLedger = <String, CashLedgerEntry>{
      for (final c in state.cashLedger) c.id: c,
    };
    for (final raw in (delta['cash_ledger'] as List? ?? [])) {
      if (raw is! Map<String, dynamic>) continue;
      final entry = CashLedgerEntry.fromMap(raw);
      existingLedger[entry.id] = entry;
    }
    final mergedLedger = existingLedger.values
        .where((c) => c.deletedAt == null)
        .toList()
      ..sort((a, b) => (b.transactionDate ?? b.createdAt ?? DateTime(0))
          .compareTo(a.transactionDate ?? a.createdAt ?? DateTime(0)));

    state = state.copyWith(
      announcements: mergedAnn,
      duesBills: mergedBills,
      duesPayments: mergedPayments,
      cashLedger: mergedLedger,
      isSyncing: false,
      lastSyncAt: DateTime.now(),
      error: null,
    );
  }

  Future<void> refresh() async {
    state = state.copyWith(isSyncing: true, error: null);
    try {
      await _engine.runDeltaSync();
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

  /// Uploads proof-of-transfer to private storage bucket. The DB stores the
  /// object PATH only (not a public URL). Sharing/reading the file requires a
  /// short-lived signed URL generated on demand via [getProofSignedUrl].
  Future<void> uploadDuesPayment({
    required DuesBill bill,
    required Uint8List imageBytes,
    String? notes,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User tidak terautentikasi');
    }

    final compressed = await RtImageCompressor.compressForUpload(imageBytes);
    final storagePath =
        '$rtId/dues/${bill.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';

    await _client.storage.from('rt-attachments').uploadBinary(
          storagePath,
          compressed,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: true,
          ),
        );

    // NOTE: server-side trigger `validate_dues_payment_insert` will override
    // amount / household_id / rt_id from `dues_bills` — client values below
    // are advisory only; the DB is the source of truth.
    await _client.from('dues_payments').insert({
      'rt_id': rtId,
      'bill_id': bill.id,
      'household_id': bill.householdId,
      'amount': bill.amount,
      'proof_url': storagePath, // path only, NOT a public URL
      'status': 'pending',
      if (notes != null && notes.isNotEmpty) 'notes': notes,
      'created_by': userId,
    });

    await _client
        .from('dues_bills')
        .update({'status': 'pending'})
        .eq('id', bill.id)
        .eq('rt_id', rtId);

    await refresh();
  }

  /// Resolves a short-lived signed URL (5 min) for a stored proof object.
  /// Accepts either a raw storage path (preferred) or a legacy full public URL
  /// (from before the bucket was made private) and extracts the path.
  Future<String?> getProofSignedUrl(String proofPathOrUrl) async {
    if (proofPathOrUrl.isEmpty) return null;
    var path = proofPathOrUrl;
    const publicMarker = '/storage/v1/object/public/rt-attachments/';
    if (proofPathOrUrl.startsWith('http')) {
      final idx = proofPathOrUrl.indexOf(publicMarker);
      if (idx < 0) {
        // Not our bucket — return untouched to preserve any legitimate legacy usage.
        return proofPathOrUrl;
      }
      path = proofPathOrUrl.substring(idx + publicMarker.length);
    }
    try {
      return await _client.storage
          .from('rt-attachments')
          .createSignedUrl(path, 300);
    } catch (_) {
      return null;
    }
  }

  /// Verifies (approves/rejects) a payment using the atomic RPC
  /// `verify_dues_payment`. The RPC locks the row, rejects non-pending
  /// payments, updates bill + inserts cash_ledger in a single transaction,
  /// and re-derives the ledger amount from `dues_bills.amount` on the server.
  Future<void> verifyDuesPayment({
    required DuesPayment payment,
    required bool approve,
    String? rejectionNotes,
  }) async {
    if (payment.status != 'pending') {
      throw Exception(
        payment.status == 'verified'
            ? 'Pembayaran sudah diverifikasi sebelumnya.'
            : 'Pembayaran sudah ditolak sebelumnya.',
      );
    }
    try {
      await _client.rpc(
        'verify_dues_payment',
        params: {
          'p_payment_id': payment.id,
          'p_approve': approve,
          'p_notes': rejectionNotes,
        },
      );
      await refresh();
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  Future<void> createCashLedgerEntry({
    required String type, // 'income' or 'expense'
    required String category,
    required String description,
    required int amount,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User tidak terautentikasi');
    }

    await _client.from('cash_ledger').insert({
      'rt_id': rtId,
      'type': type,
      'category': category,
      'description': description,
      'amount': amount,
      'transaction_date': DateTime.now().toUtc().toIso8601String(),
      'created_by': userId,
    });

    await refresh();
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