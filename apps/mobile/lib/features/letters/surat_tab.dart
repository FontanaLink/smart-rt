import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/env.dart';
import '../dashboard/providers/sync_provider.dart';
import '../finance/finance_models.dart' show formatShortDate;
import '../profile/user_profile.dart';
import 'letter_models.dart';

class SuratTab extends ConsumerWidget {
  final UserProfile profile;

  const SuratTab({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!AppEnv.isConfigured) {
      return const _SetupNotice(
        message:
            'Hubungkan Supabase untuk mengajukan surat pengantar dan memproses pengajuan warga.',
      );
    }

    final syncState = ref.watch(syncStateProvider(profile.rtId));
    final isPengurus = profile.isPengurus;
    final canProcessLetters = profile.canProcessLetters;

    final letters = isPengurus
        ? syncState.letters
        : syncState.letters
            .where((l) => l.createdBy == profile.id)
            .toList(growable: false);

    final pendingCount = letters.where((l) => l.isPending).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isPengurus ? 'Kotak Surat Masuk' : 'Surat Saya',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    Text(
                      isPengurus
                          ? '$pendingCount pengajuan menunggu tindakan'
                          : 'Riwayat pengajuan surat pengantar',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (!isPengurus)
                FilledButton.icon(
                  onPressed: () => _showCreateSuratSheet(context, ref),
                  icon: const Icon(Icons.note_add_outlined),
                  label: const Text('Ajukan'),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(syncStateProvider(profile.rtId).notifier).refresh(),
            child: letters.isEmpty
                ? _buildEmpty(context, isPengurus, canProcessLetters)
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: letters.length,
                    itemBuilder: (context, i) => _buildLetterCard(
                      context,
                      ref,
                      letters[i],
                      canProcessLetters,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty(
      BuildContext context, bool isPengurus, bool canProcessLetters) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 48),
        Icon(
          isPengurus ? Icons.mark_email_read_outlined : Icons.outbox_outlined,
          size: 56,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            isPengurus
                ? 'Belum ada pengajuan surat dari warga.'
                : 'Anda belum pernah mengajukan surat.\nTekan tombol Ajukan untuk memulai.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }

  Widget _buildLetterCard(
    BuildContext context,
    WidgetRef ref,
    LetterRequest letter,
    bool canProcessLetters,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    letter.letterType,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                _statusChip(letter.status, letter.statusLabel),
              ],
            ),
            const SizedBox(height: 8),
            Text('Keperluan: ${letter.purpose}'),
            if (letter.letterNumber != null &&
                letter.letterNumber!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.tag,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'No. Surat: ${letter.letterNumber}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ],
            if (letter.notes != null && letter.notes!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Catatan: ${letter.notes}',
                style: TextStyle(
                  color: letter.isRejected
                      ? Theme.of(context).colorScheme.error
                      : null,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Diajukan: ${formatShortDate(letter.createdAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (canProcessLetters && letter.isPending) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  if (letter.status == 'BARU')
                    OutlinedButton(
                      onPressed: () => _runAction(
                        context,
                        ref,
                        () => ref
                            .read(syncStateProvider(profile.rtId).notifier)
                            .updateLetterStatus(
                              letterId: letter.id,
                              status: 'DIPROSES',
                            ),
                        'Pengajuan ditandai sedang diproses.',
                      ),
                      child: const Text('Proses'),
                    ),
                  FilledButton.icon(
                    onPressed: () =>
                        _showApproveSheet(context, ref, letter),
                    icon: const Icon(Icons.verified_outlined, size: 18),
                    label: const Text('Setujui'),
                  ),
                  OutlinedButton(
                    onPressed: () => _showRejectSheet(context, ref, letter),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    child: const Text('Tolak'),
                  ),
                ],
              ),
            ],
            if (canProcessLetters && letter.isApproved) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: () => _runAction(
                    context,
                    ref,
                    () => ref
                        .read(syncStateProvider(profile.rtId).notifier)
                        .updateLetterStatus(
                          letterId: letter.id,
                          status: 'SELESAI',
                        ),
                    'Surat ditandai selesai & siap diambil.',
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('Tandai Selesai'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusChip(String status, String label) {
    final (color, fg) = switch (status) {
      'BARU' => (Colors.orange, Colors.orange.shade700),
      'DIPROSES' => (Colors.blue, Colors.blue.shade700),
      'DISETUJUI' => (Colors.cyanAccent, Colors.cyanAccent.shade700),
      'SELESAI' => (Colors.green, Colors.green.shade700),
      'DITOLAK' => (Colors.red, Colors.red.shade700),
      _ => (Colors.grey, Colors.grey.shade700),
    };
    return Chip(
      label: Text(
        label,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
      backgroundColor: color.withValues(alpha: 0.12),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }

  Future<void> _runAction(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
    String successMessage,
  ) async {
    try {
      await action();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(successMessage)),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal: $e')),
        );
      }
    }
  }

  // ----- Create sheet -------------------------------------------------------

  void _showCreateSuratSheet(BuildContext context, WidgetRef ref) {
    final formKey = GlobalKey<FormState>();
    final purposeController = TextEditingController();
    String letterType = 'Surat Pengantar Domisili';
    bool isSubmitting = false;

    const types = [
      'Surat Pengantar Domisili',
      'Surat Pengantar Usaha',
      'Surat Pengantar Nikah',
      'Surat Pengantar SKCK',
      'Surat Keterangan Tidak Mampu',
      'Surat Pengantar Umum',
    ];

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
                  'Ajukan Surat Baru',
                  style: Theme.of(ctx).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: letterType,
                  items: types
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => letterType = v);
                  },
                  decoration: const InputDecoration(
                    labelText: 'Jenis Surat',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: purposeController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Keperluan',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                    hintText:
                        'Contoh: pengajuan beasiswa anak, pembuatan SKCK, dll.',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Keperluan wajib diisi'
                      : null,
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
                                .read(syncStateProvider(profile.rtId).notifier)
                                .createLetterRequest(
                                  letterType: letterType,
                                  purpose: purposeController.text.trim(),
                                  householdId: profile.householdId,
                                );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content:
                                      Text('Pengajuan surat berhasil dikirim.'),
                                ),
                              );
                            }
                          } catch (e) {
                            setSheetState(() => isSubmitting = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Gagal mengajukan: $e'),
                                ),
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
                      : const Text('Kirim Pengajuan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ----- Approve sheet (issue letter number) --------------------------------

  void _showApproveSheet(
    BuildContext context,
    WidgetRef ref,
    LetterRequest letter,
  ) {
    final formKey = GlobalKey<FormState>();
    final numberController = TextEditingController(
      text: '${DateTime.now().year}/RT/___',
    );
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
                  'Setujui & Terbitkan Nomor',
                  style: Theme.of(ctx).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  '${letter.letterType} â€¢ ${letter.purpose}',
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: numberController,
                  decoration: const InputDecoration(
                    labelText: 'Nomor Surat',
                    border: OutlineInputBorder(),
                    hintText: '2025/RT05/001',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Nomor surat wajib diisi'
                      : null,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setSheetState(() => isSubmitting = true);
                          try {
                            await ref
                                .read(syncStateProvider(profile.rtId).notifier)
                                .updateLetterStatus(
                                  letterId: letter.id,
                                  status: 'DISETUJUI',
                                  letterNumber: numberController.text.trim(),
                                );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Surat disetujui & nomor diterbitkan.',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            setSheetState(() => isSubmitting = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Gagal menyetujui: $e'),
                                ),
                              );
                            }
                          }
                        },
                  icon: const Icon(Icons.verified_outlined),
                  label: isSubmitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Setujui & Terbitkan'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ----- Reject sheet -------------------------------------------------------

  void _showRejectSheet(
    BuildContext context,
    WidgetRef ref,
    LetterRequest letter,
  ) {
    final formKey = GlobalKey<FormState>();
    final notesController = TextEditingController();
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
                  'Tolak Pengajuan Surat',
                  style: Theme.of(ctx).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: notesController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Alasan Penolakan',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                    hintText:
                        'Contoh: dokumen pendukung belum lengkap, silakan ajukan ulang.',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Alasan penolakan wajib diisi'
                      : null,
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
                                .read(syncStateProvider(profile.rtId).notifier)
                                .updateLetterStatus(
                                  letterId: letter.id,
                                  status: 'DITOLAK',
                                  notes: notesController.text.trim(),
                                );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Pengajuan surat ditolak.'),
                                ),
                              );
                            }
                          } catch (e) {
                            setSheetState(() => isSubmitting = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Gagal menolak: $e'),
                                ),
                              );
                            }
                          }
                        },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                    foregroundColor: Theme.of(ctx).colorScheme.onError,
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Tolak Pengajuan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SetupNotice extends StatelessWidget {
  final String message;
  const _SetupNotice({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.cloud_off),
          title: const Text('Mode Setup'),
          subtitle: Text(message),
        ),
      ),
    );
  }
}


