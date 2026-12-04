import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/image_compressor.dart';
import '../../../core/sync_engine.dart';
import '../../finance/finance_models.dart';
import '../../letters/letter_models.dart';
import '../../reports/report_models.dart';

class Announcement {
  final String id;
  final String rtId;
  final String title;
  final String body;
  final String category;
  final bool isPinned;
  final DateTime? publishedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  const Announcement({
    required this.id,
    required this.rtId,
    required this.title,
    required this.body,
    this.category = 'Umum',
    required this.isPinned,
    this.publishedAt,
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
      category: (map['category'] ?? 'Umum').toString(),
      isPinned: map['is_pinned'] as bool? ?? false,
      publishedAt: map['published_at'] != null
          ? DateTime.tryParse(map['published_at'].toString())
          : (map['created_at'] != null
              ? DateTime.tryParse(map['created_at'].toString())
              : null),
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString())
          : null,
      deletedAt: map['deleted_at'] != null
          ? DateTime.tryParse(map['deleted_at'].toString())
          : null,
    );
  }
}

class SyncState {
  final List<Announcement> announcements;
  final List<DuesBill> duesBills;
  final List<DuesPayment> duesPayments;
  final List<CashLedgerEntry> cashLedger;
  final List<LetterRequest> letters;
  final List<CitizenReport> reports;
  final bool isSyncing;
  final DateTime? lastSyncAt;
  final String? error;

  const SyncState({
    this.announcements = const [],
    this.duesBills = const [],
    this.duesPayments = const [],
    this.cashLedger = const [],
    this.letters = const [],
    this.reports = const [],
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
    List<LetterRequest>? letters,
    List<CitizenReport>? reports,
    bool? isSyncing,
    Object? lastSyncAt = _unset,
    Object? error = _unset,
  }) {
    return SyncState(
      announcements: announcements ?? this.announcements,
      duesBills: duesBills ?? this.duesBills,
      duesPayments: duesPayments ?? this.duesPayments,
      cashLedger: cashLedger ?? this.cashLedger,
      letters: letters ?? this.letters,
      reports: reports ?? this.reports,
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
        return (b.publishedAt ?? b.createdAt ?? DateTime(0))
            .compareTo(a.publishedAt ?? a.createdAt ?? DateTime(0));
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

    // 5. Letter Requests
    final existingLetters = <String, LetterRequest>{
      for (final l in state.letters) l.id: l,
    };
    for (final raw in (delta['letter_requests'] as List? ?? [])) {
      if (raw is! Map<String, dynamic>) continue;
      final letter = LetterRequest.fromMap(raw);
      existingLetters[letter.id] = letter;
    }
    final mergedLetters = existingLetters.values
        .where((l) => l.deletedAt == null)
        .toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0))
          .compareTo(a.createdAt ?? DateTime(0)));

    // 6. Citizen Reports
    final existingReports = <String, CitizenReport>{
      for (final r in state.reports) r.id: r,
    };
    for (final raw in (delta['citizen_reports'] as List? ?? [])) {
      if (raw is! Map<String, dynamic>) continue;
      final report = CitizenReport.fromMap(raw);
      existingReports[report.id] = report;
    }
    final mergedReports = existingReports.values
        .where((r) => r.deletedAt == null)
        .toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0))
          .compareTo(a.createdAt ?? DateTime(0)));

    state = state.copyWith(
      announcements: mergedAnn,
      duesBills: mergedBills,
      duesPayments: mergedPayments,
      cashLedger: mergedLedger,
      letters: mergedLetters,
      reports: mergedReports,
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
    required String category,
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
        'category': category,
        'is_pinned': isPinned,
        'created_by': userId,
        // published_at defaults to now() on DB level; optionally set here:
        // 'published_at': DateTime.now().toUtc().toIso8601String(),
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

  Future<void> deleteAnnouncement(String announcementId) async {
    state = state.copyWith(isSyncing: true, error: null);
    try {
      // Soft delete: set deleted_at
      await _client
          .from('announcements')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', announcementId)
          .eq('rt_id', rtId);
      await refresh();
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        error: 'Gagal menghapus pengumuman: $e',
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

  /// Resolves a short-lived signed URL (5 min) for a stored object in the
  /// private `rt-attachments` bucket. Accepts either a raw storage path
  /// (preferred) or a legacy full public URL and extracts the path.
  Future<String?> getProofSignedUrl(String proofPathOrUrl) async {
    if (proofPathOrUrl.isEmpty) return null;
    var path = proofPathOrUrl;
    const publicMarker = '/storage/v1/object/public/rt-attachments/';
    if (proofPathOrUrl.startsWith('http')) {
      final idx = proofPathOrUrl.indexOf(publicMarker);
      if (idx < 0) {
        // Not our bucket — return untouched to preserve legacy usage.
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
  /// `verify_dues_payment`.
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

  // ----- Letters ------------------------------------------------------------

  /// Warga submits a new letter request. RLS restricts read to creator for
  /// warga; pengurus see the whole RT inbox.
  Future<void> createLetterRequest({
    required String letterType,
    required String purpose,
    String? householdId,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User tidak terautentikasi');
    }
    await _client.from('letter_requests').insert({
      'rt_id': rtId,
      if (householdId != null && householdId.isNotEmpty)
        'household_id': householdId,
      'letter_type': letterType,
      'purpose': purpose,
      'status': 'BARU',
      'created_by': userId,
    });
    await refresh();
  }

  /// Pengurus updates letter status and (optionally) issues the letter number.
  Future<void> updateLetterStatus({
    required String letterId,
    required String status,
    String? letterNumber,
    String? notes,
  }) async {
    final updates = <String, dynamic>{'status': status};
    if (letterNumber != null && letterNumber.trim().isNotEmpty) {
      updates['letter_number'] = letterNumber.trim();
    }
    if (notes != null) {
      updates['admin_notes'] = notes;
    }
    try {
      await _client
          .from('letter_requests')
          .update(updates)
          .eq('id', letterId)
          .eq('rt_id', rtId);
      await refresh();
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  // ----- Citizen Reports ----------------------------------------------------

  /// Warga submits a new report with an optional compressed photo.
  Future<void> createCitizenReport({
    required String category,
    required String title,
    required String description,
    Uint8List? photoBytes,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User tidak terautentikasi');
    }

    String? photoPath;
    if (photoBytes != null && photoBytes.isNotEmpty) {
      final compressed = await RtImageCompressor.compressForUpload(photoBytes);
      photoPath =
          '$rtId/reports/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await _client.storage.from('rt-attachments').uploadBinary(
            photoPath,
            compressed,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );
    }

    await _client.from('citizen_reports').insert({
      'rt_id': rtId,
      'category': category,
      'title': title,
      'description': description,
      if (photoPath != null) 'photo_path': photoPath,
      'status': 'BARU',
      'created_by': userId,
    });
    await refresh();
  }

  /// Pengurus updates report status (BARU → DIPROSES → SELESAI) + optional note.
  Future<void> updateReportStatus({
    required String reportId,
    required String status,
    String? notes,
  }) async {
    final updates = <String, dynamic>{'status': status};
    if (notes != null && notes.trim().isNotEmpty) {
      updates['resolution_note'] = notes.trim();
    }
    try {
      await _client
          .from('citizen_reports')
          .update(updates)
          .eq('id', reportId)
          .eq('rt_id', rtId);
      await refresh();
    } on PostgrestException catch (e) {
      throw Exception(e.message);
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