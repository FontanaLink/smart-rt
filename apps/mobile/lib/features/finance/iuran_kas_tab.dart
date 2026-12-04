import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/env.dart';
import '../dashboard/providers/sync_provider.dart';
import '../profile/user_profile.dart';
import 'finance_models.dart';

class IuranKasTab extends ConsumerStatefulWidget {
  final UserProfile profile;

  const IuranKasTab({super.key, required this.profile});

  @override
  ConsumerState<IuranKasTab> createState() => _IuranKasTabState();
}

class _IuranKasTabState extends ConsumerState<IuranKasTab> {
  int _sectionIndex = 0; // 0: Iuran Saya, 1: Kas RT, 2: Verifikasi

  // Tracks payments currently being verified to prevent double-tap / retry
  // from firing multiple RPC calls. Combined with the atomic server RPC,
  // this makes duplicate cash_ledger inserts impossible.
  final Set<String> _verifyingIds = {};

  @override
  Widget build(BuildContext context) {
    if (!AppEnv.isConfigured) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Card(
          child: const ListTile(
            leading: Icon(Icons.cloud_off),
            title: Text('Mode Setup'),
            subtitle: Text(
              'Hubungkan Supabase untuk mengakses tagihan iuran, upload bukti transfer, dan transparansi kas RT.',
            ),
          ),
        ),
      );
    }

    final syncState = ref.watch(syncStateProvider(widget.profile.rtId));
    final canManage = widget.profile.canManageFinance;

    final pendingCount = syncState.duesPayments
        .where((p) => p.status == 'pending')
        .length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SegmentedButton<int>(
            segments: [
              const ButtonSegment(
                value: 0,
                icon: Icon(Icons.receipt_long_outlined),
                label: Text('Iuran Saya'),
              ),
              const ButtonSegment(
                value: 1,
                icon: Icon(Icons.account_balance_wallet_outlined),
                label: Text('Kas RT'),
              ),
              if (canManage)
                ButtonSegment(
                  value: 2,
                  icon: const Icon(Icons.verified_user_outlined),
                  label: Text(
                    pendingCount > 0 ? 'Verifikasi ($pendingCount)' : 'Verifikasi',
                  ),
                ),
            ],
            selected: {_sectionIndex},
            onSelectionChanged: (selected) {
              setState(() => _sectionIndex = selected.first);
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => ref
                .read(syncStateProvider(widget.profile.rtId).notifier)
                .refresh(),
            child: switch (_sectionIndex) {
              0 => _buildMyDues(syncState),
              1 => _buildCashLedger(syncState, canManage),
              2 when canManage => _buildVerificationList(syncState),
              _ => _buildMyDues(syncState),
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMyDues(SyncState syncState) {
    final householdId = widget.profile.householdId;
    final myBills = householdId == null || householdId.isEmpty
        ? <DuesBill>[]
        : syncState.duesBills
            .where((b) => b.householdId == householdId)
            .toList();

    if (householdId == null || householdId.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('KK Belum Terhubung'),
              subtitle: Text(
                'Akun Anda belum terhubung ke data Kartu Keluarga. Hubungi pengurus RT untuk memperbarui profil.',
              ),
            ),
          ),
        ],
      );
    }

    if (myBills.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 48),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 56,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  'Belum ada tagihan iuran untuk KK Anda.',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: myBills.length,
      itemBuilder: (context, index) {
        final bill = myBills[index];
        final relatedPayments = syncState.duesPayments
            .where((p) => p.billId == bill.id)
            .toList();
        final latestPayment =
            relatedPayments.isNotEmpty ? relatedPayments.first : null;

        final canUpload = bill.status != 'paid' &&
            (latestPayment == null || latestPayment.status == 'rejected');

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        bill.title,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                    _buildBillStatusChip(bill.status),
                  ],
                ),
                const SizedBox(height: 6),
                Text('Periode: ${bill.period}'),
                const SizedBox(height: 4),
                Text(
                  formatRupiah(bill.amount),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                if (latestPayment != null &&
                    latestPayment.status == 'rejected' &&
                    latestPayment.notes != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Ditolak: ${latestPayment.notes}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                if (canUpload) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: () => _showUploadProofSheet(bill),
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Upload Bukti Transfer'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBillStatusChip(String status) {
    final (label, color) = switch (status) {
      'paid' => ('Lunas', Colors.green),
      'pending' => ('Menunggu Verifikasi', Colors.orange),
      'overdue' => ('Terlambat', Colors.red),
      _ => ('Belum Lunas', Colors.grey),
    };

    return Chip(
      label: Text(
        label,
        style: TextStyle(
          color: color.shade700,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
      backgroundColor: color.withValues(alpha: 0.12),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildCashLedger(SyncState syncState, bool canManage) {
    int totalIncome = 0;
    int totalExpense = 0;
    for (final entry in syncState.cashLedger) {
      if (entry.isIncome) {
        totalIncome += entry.amount;
      } else {
        totalExpense += entry.amount;
      }
    }
    final balance = totalIncome - totalExpense;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saldo Kas RT Transparan',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  formatRupiah(balance),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildSummaryMini(
                        'Kas Masuk',
                        formatRupiah(totalIncome),
                        Icons.arrow_downward,
                        Colors.green.shade700,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildSummaryMini(
                        'Kas Keluar',
                        formatRupiah(totalExpense),
                        Icons.arrow_upward,
                        Colors.red.shade700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (canManage) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _showAddCashEntrySheet,
              icon: const Icon(Icons.add),
              label: const Text('Catat Kas Masuk / Keluar'),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Mutasi Kas',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        if (syncState.cashLedger.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text('Belum ada mutasi kas.')),
          )
        else
          ...syncState.cashLedger.map((entry) {
            final isIncome = entry.isIncome;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: (isIncome ? Colors.green : Colors.red)
                      .withValues(alpha: 0.12),
                  child: Icon(
                    isIncome ? Icons.arrow_downward : Icons.arrow_upward,
                    color: isIncome ? Colors.green.shade700 : Colors.red.shade700,
                  ),
                ),
                title: Text(entry.description.isNotEmpty
                    ? entry.description
                    : entry.category),
                subtitle: Text(
                  '${entry.category} â€¢ ${formatShortDate(entry.transactionDate)}',
                ),
                trailing: Text(
                  '${isIncome ? '+' : '-'} ${formatRupiah(entry.amount)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isIncome ? Colors.green.shade700 : Colors.red.shade700,
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildSummaryMini(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationList(SyncState syncState) {
    final pendingPayments = syncState.duesPayments
        .where((p) => p.status == 'pending')
        .toList();

    if (pendingPayments.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          SizedBox(height: 48),
          Center(child: Text('Tidak ada pembayaran yang menunggu verifikasi.')),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: pendingPayments.length,
      itemBuilder: (context, index) {
        final payment = pendingPayments[index];
        final isVerifying = _verifyingIds.contains(payment.id);
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      formatRupiah(payment.amount),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    Text(
                      formatShortDate(payment.createdAt),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('KK: ${payment.householdId}'),
                if (payment.notes != null && payment.notes!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Catatan: ${payment.notes}'),
                ],
                if (payment.proofUrl.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: _ProofImage(
                      rtId: widget.profile.rtId,
                      proofPath: payment.proofUrl,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: isVerifying
                          ? null
                          : () => _handleVerify(payment, false),
                      child: const Text('Tolak'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: isVerifying
                          ? null
                          : () => _handleVerify(payment, true),
                      child: isVerifying
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Setujui (Lunas)'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleVerify(DuesPayment payment, bool approve) async {
    // Pre-flight guard against stale UI actions on already-processed rows.
    if (payment.status != 'pending') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pembayaran sudah diproses sebelumnya.')),
      );
      return;
    }
    // In-flight lock: swallow rapid double-taps before the RPC returns.
    if (_verifyingIds.contains(payment.id)) return;
    setState(() => _verifyingIds.add(payment.id));

    try {
      await ref
          .read(syncStateProvider(widget.profile.rtId).notifier)
          .verifyDuesPayment(
            payment: payment,
            approve: approve,
            rejectionNotes: approve ? null : 'Bukti transfer tidak valid',
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'Pembayaran disetujui & dicatat ke kas RT.'
                : 'Pembayaran ditolak.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memproses verifikasi: $e')),
      );
    } finally {
      if (mounted) setState(() => _verifyingIds.remove(payment.id));
    }
  }

  void _showUploadProofSheet(DuesBill bill) {
    final notesController = TextEditingController();
    XFile? pickedFile;
    bool isUploading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Upload Bukti Transfer',
                style: Theme.of(ctx).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                '${bill.title} (${bill.period}) â€¢ ${formatRupiah(bill.amount)}',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: isUploading
                    ? null
                    : () async {
                        final picker = ImagePicker();
                        final file = await picker.pickImage(
                          source: ImageSource.gallery,
                        );
                        if (file != null) {
                          setSheetState(() => pickedFile = file);
                        }
                      },
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(
                  pickedFile == null
                      ? 'Pilih Foto Bukti Transfer'
                      : 'Foto dipilih: ${pickedFile!.name}',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                decoration: const InputDecoration(
                  labelText: 'Catatan (opsional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: (pickedFile == null || isUploading)
                    ? null
                    : () async {
                        setSheetState(() => isUploading = true);
                        try {
                          final bytes = await pickedFile!.readAsBytes();
                          await ref
                              .read(syncStateProvider(widget.profile.rtId)
                                  .notifier)
                              .uploadDuesPayment(
                                bill: bill,
                                imageBytes: bytes,
                                notes: notesController.text.trim(),
                              );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Bukti transfer berhasil diunggah.',
                                ),
                              ),
                            );
                          }
                        } catch (e) {
                          setSheetState(() => isUploading = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Gagal upload: $e')),
                            );
                          }
                        }
                      },
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: isUploading
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Kirim Bukti Transfer'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddCashEntrySheet() {
    final formKey = GlobalKey<FormState>();
    final categoryController = TextEditingController(text: 'Operasional RT');
    final descController = TextEditingController();
    final amountController = TextEditingController();
    String type = 'income';
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Catat Kas RT',
                  style: Theme.of(ctx).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'income', label: Text('Kas Masuk')),
                    ButtonSegment(value: 'expense', label: Text('Kas Keluar')),
                  ],
                  selected: {type},
                  onSelectionChanged: (v) => setSheetState(() => type = v.first),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: categoryController,
                  decoration: const InputDecoration(
                    labelText: 'Kategori',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: descController,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nominal (Rp)',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final parsed = int.tryParse(v?.trim() ?? '');
                    if (parsed == null || parsed <= 0) {
                      return 'Masukkan nominal yang valid';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setSheetState(() => isSubmitting = true);
                          try {
                            await ref
                                .read(syncStateProvider(widget.profile.rtId)
                                    .notifier)
                                .createCashLedgerEntry(
                                  type: type,
                                  category: categoryController.text.trim(),
                                  description: descController.text.trim(),
                                  amount: int.parse(amountController.text.trim()),
                                );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Mutasi kas berhasil dicatat.'),
                                ),
                              );
                            }
                          } catch (e) {
                            setSheetState(() => isSubmitting = false);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Gagal menyimpan: $e')),
                              );
                            }
                          }
                        },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Simpan Mutasi Kas'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders a proof-of-transfer image from the private `rt-attachments` bucket
/// by resolving a short-lived signed URL on load. Never exposes a public URL.
class _ProofImage extends ConsumerStatefulWidget {
  final String rtId;
  final String proofPath;

  const _ProofImage({required this.rtId, required this.proofPath});

  @override
  ConsumerState<_ProofImage> createState() => _ProofImageState();
}

class _ProofImageState extends ConsumerState<_ProofImage> {
  String? _signedUrl;
  bool _loading = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final url = await ref
          .read(syncStateProvider(widget.rtId).notifier)
          .getProofSignedUrl(widget.proofPath);
      if (!mounted) return;
      setState(() {
        _signedUrl = url;
        _loading = false;
        _error = url == null || url.isEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Container(
        height: 180,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error || _signedUrl == null) {
      return Container(
        height: 80,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(
          child: Text('Gagal memuat gambar bukti transfer'),
        ),
      );
    }
    return Image.network(
      _signedUrl!,
      height: 180,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        height: 80,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(
          child: Text('Gagal memuat gambar bukti transfer'),
        ),
      ),
    );
  }
}
