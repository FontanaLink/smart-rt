import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/env.dart';
import '../dashboard/providers/sync_provider.dart';
import '../finance/finance_models.dart' show formatShortDate;
import '../profile/user_profile.dart';
import 'report_models.dart';

class LaporanTab extends ConsumerWidget {
  final UserProfile profile;

  const LaporanTab({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!AppEnv.isConfigured) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Card(
          child: ListTile(
            leading: const Icon(Icons.cloud_off),
            title: const Text('Mode Setup'),
            subtitle: const Text(
              'Hubungkan Supabase untuk melaporkan masalah dan memantau status penanganan aduan warga.',
            ),
          ),
        ),
      );
    }

    final syncState = ref.watch(syncStateProvider(profile.rtId));
    final canProcess = profile.canProcessReports;

    final reports = canProcess
        ? syncState.reports
        : syncState.reports
            .where((r) => r.createdBy == profile.id)
            .toList(growable: false);

    final openCount = reports.where((r) => r.isOpen).length;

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
                      canProcess ? 'Aduan Warga' : 'Aduan Saya',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    Text(
                      canProcess
                          ? '$openCount aduan dalam penanganan'
                          : 'Pantau status aduan yang Anda kirim',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (!canProcess)
                FilledButton.icon(
                  onPressed: () =>
                      _showCreateReportSheet(context, ref, profile),
                  icon: const Icon(Icons.add_alert_outlined),
                  label: const Text('Laporkan'),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(syncStateProvider(profile.rtId).notifier).refresh(),
            child: reports.isEmpty
                ? _buildEmpty(context, canProcess)
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: reports.length,
                    itemBuilder: (context, i) => _buildReportCard(
                      context,
                      ref,
                      reports[i],
                      canProcess,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty(BuildContext context, bool canProcess) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 48),
        Icon(
          Icons.forum_outlined,
          size: 56,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            canProcess
                ? 'Belum ada aduan warga untuk ditindaklanjuti.'
                : 'Belum ada aduan dari Anda.\nTekan tombol Laporkan untuk menyampaikan masalah.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }

  Widget _buildReportCard(
    BuildContext context,
    WidgetRef ref,
    CitizenReport report,
    bool canProcess,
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
                    report.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                _statusChip(report.status, report.statusLabel),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.label_outline,
                  size: 14,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  report.category,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(report.description),
            if (report.photoUrl != null && report.photoUrl!.isNotEmpty) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: _ReportPhoto(
                  rtId: profile.rtId,
                  photoPath: report.photoUrl!,
                ),
              ),
            ],
            if (report.notes != null && report.notes!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Tanggapan pengurus: ${report.notes}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Dilaporkan: ${formatShortDate(report.createdAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (canProcess && report.isOpen) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  if (report.status == 'BARU')
                    OutlinedButton(
                      onPressed: () => _runAction(
                        context,
                        ref,
                        () => ref
                            .read(syncStateProvider(profile.rtId).notifier)
                            .updateReportStatus(
                              reportId: report.id,
                              status: 'DIPROSES',
                            ),
                        'Aduan ditandai sedang diproses.',
                      ),
                      child: const Text('Proses'),
                    ),
                  if (report.status == 'DIPROSES')
                    FilledButton.icon(
                      onPressed: () =>
                          _showResolveSheet(context, ref, report),
                      icon: const Icon(Icons.task_alt, size: 18),
                      label: const Text('Selesaikan'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusChip(String status, String label) {
    final (color, fg) = switch (status) {
      'BARU' => (Colors.orange, Colors.orange.shade800),
      'DIPROSES' => (Colors.blue, Colors.blue.shade800),
      'SELESAI' => (Colors.green, Colors.green.shade800),
      _ => (Colors.grey, Colors.grey.shade800),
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

  // ----- Create report sheet ------------------------------------------------

  void _showCreateReportSheet(
    BuildContext context,
    WidgetRef ref,
    UserProfile profile,
  ) {
    final formKey = GlobalKey<FormState>();
    final titleController = TextEditingController();
    final descController = TextEditingController();
    String category = 'Fasilitas Umum';
    XFile? pickedFile;
    bool isSubmitting = false;

    const categories = [
      'Fasilitas Umum',
      'Keamanan',
      'Kebersihan',
      'Infrastruktur',
      'Sosial',
      'Lainnya',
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
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Buat Aduan Baru',
                    style: Theme.of(ctx).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    items: categories
                        .map((c) =>
                            DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setSheetState(() => category = v);
                    },
                    decoration: const InputDecoration(
                      labelText: 'Kategori',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: titleController,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Judul Singkat',
                      border: OutlineInputBorder(),
                      hintText: 'Contoh: Lampu jalan di Gang Mawar mati',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Judul wajib diisi'
                            : null,
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: descController,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Deskripsi Masalah',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                      hintText:
                          'Jelaskan lokasi, waktu, dan detail kondisi masalah.',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Deskripsi wajib diisi'
                            : null,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            try {
                              final picker = ImagePicker();
                              final file = await picker.pickImage(
                                source: ImageSource.gallery,
                                imageQuality: 85,
                              );
                              if (file != null) {
                                setSheetState(() => pickedFile = file);
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Gagal memilih foto: $e',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(
                      pickedFile == null
                          ? 'Lampirkan Foto (opsional)'
                          : 'Foto terpilih: ${pickedFile!.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            if (!formKey.currentState!.validate()) return;
                            setSheetState(() => isSubmitting = true);
                            try {
                              Uint8List? bytes;
                              if (pickedFile != null) {
                                bytes = await pickedFile!.readAsBytes();
                              }
                              await ref
                                  .read(syncStateProvider(profile.rtId)
                                      .notifier)
                                  .createCitizenReport(
                                    category: category,
                                    title: titleController.text.trim(),
                                    description: descController.text.trim(),
                                    photoBytes: bytes,
                                  );
                              if (ctx.mounted) Navigator.of(ctx).pop();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content:
                                        Text('Aduan berhasil dikirim.'),
                                  ),
                                );
                              }
                            } catch (e) {
                              setSheetState(() => isSubmitting = false);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Gagal mengirim aduan: $e'),
                                  ),
                                );
                              }
                            }
                          },
                    icon: const Icon(Icons.send_outlined),
                    label: isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Kirim Aduan'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ----- Resolve sheet ------------------------------------------------------

  void _showResolveSheet(
    BuildContext context,
    WidgetRef ref,
    CitizenReport report,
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
                  'Selesaikan Aduan',
                  style: Theme.of(ctx).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  report.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: notesController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Tanggapan / Tindakan',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                    hintText:
                        'Contoh: lampu sudah diganti oleh petugas kelurahan pada 20 Jan.',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Tanggapan wajib diisi'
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
                                .updateReportStatus(
                                  reportId: report.id,
                                  status: 'SELESAI',
                                  notes: notesController.text.trim(),
                                );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Aduan ditandai selesai.'),
                                ),
                              );
                            }
                          } catch (e) {
                            setSheetState(() => isSubmitting = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Gagal menyelesaikan: $e'),
                                ),
                              );
                            }
                          }
                        },
                  icon: const Icon(Icons.task_alt),
                  label: isSubmitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Tandai Selesai'),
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
}

/// Renders a report photo from the private `rt-attachments` bucket by
/// resolving a short-lived signed URL on load (never exposes a public URL).
class _ReportPhoto extends ConsumerStatefulWidget {
  final String rtId;
  final String photoPath;

  const _ReportPhoto({required this.rtId, required this.photoPath});

  @override
  ConsumerState<_ReportPhoto> createState() => _ReportPhotoState();
}

class _ReportPhotoState extends ConsumerState<_ReportPhoto> {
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
          .getProofSignedUrl(widget.photoPath);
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
        child: const Center(child: Text('Gagal memuat foto aduan')),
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
        child: const Center(child: Text('Gagal memuat foto aduan')),
      ),
    );
  }
}