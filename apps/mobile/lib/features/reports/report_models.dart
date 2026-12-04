import 'package:flutter/foundation.dart';

@immutable
class CitizenReport {
  final String id;
  final String rtId;
  final String category;
  final String title;
  final String description;
  final String? photoUrl; // storage path in `rt-attachments`
  final String status; // BARU, DIPROSES, SELESAI
  final String? notes; // maps to resolution_note column in DB
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  const CitizenReport({
    required this.id,
    required this.rtId,
    required this.category,
    required this.title,
    required this.description,
    this.photoUrl,
    required this.status,
    this.notes,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  bool get isOpen => status == 'BARU' || status == 'DIPROSES';
  bool get isDone => status == 'SELESAI';

  String get statusLabel => switch (status) {
        'BARU' => 'Baru',
        'DIPROSES' => 'Diproses',
        'SELESAI' => 'Selesai',
        _ => status,
      };

  factory CitizenReport.fromMap(Map<String, dynamic> map) {
    return CitizenReport(
      id: map['id'] as String,
      rtId: (map['rt_id'] ?? '').toString(),
      category: (map['category'] ?? 'Umum').toString(),
      title: (map['title'] ?? '').toString(),
      description:
          (map['description'] ?? map['body'] ?? '').toString(),
      photoUrl: (map['photo_path'] ?? map['photo_url'] ?? map['attachment_url'])
          ?.toString(),
      status: ((map['status'] ?? 'BARU').toString()).toUpperCase(),
      notes: (map['resolution_note'] ?? map['notes'])?.toString(),
      createdBy: map['created_by']?.toString(),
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