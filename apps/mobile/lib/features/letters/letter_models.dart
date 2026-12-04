import 'package:flutter/foundation.dart';

@immutable
class LetterRequest {
  final String id;
  final String rtId;
  final String? householdId;
  final String letterType;
  final String purpose;
  final String status; // BARU, DIPROSES, DISETUJUI, DITOLAK, SELESAI
  final String? letterNumber;
  final String? notes; // maps to admin_notes column in DB
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  const LetterRequest({
    required this.id,
    required this.rtId,
    this.householdId,
    required this.letterType,
    required this.purpose,
    required this.status,
    this.letterNumber,
    this.notes,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  bool get isPending => status == 'BARU' || status == 'DIPROSES';
  bool get isApproved => status == 'DISETUJUI';
  bool get isRejected => status == 'DITOLAK';
  bool get isDone => status == 'SELESAI';

  String get statusLabel => switch (status) {
        'BARU' => 'Baru',
        'DIPROSES' => 'Diproses',
        'DISETUJUI' => 'Disetujui',
        'DITOLAK' => 'Ditolak',
        'SELESAI' => 'Selesai',
        _ => status,
      };

  factory LetterRequest.fromMap(Map<String, dynamic> map) {
    return LetterRequest(
      id: map['id'] as String,
      rtId: (map['rt_id'] ?? '').toString(),
      householdId: map['household_id']?.toString(),
      letterType: (map['letter_type'] ?? map['type'] ?? 'Surat Pengantar')
          .toString(),
      purpose: (map['purpose'] ?? map['keperluan'] ?? '').toString(),
      status: ((map['status'] ?? 'BARU').toString()).toUpperCase(),
      letterNumber: map['letter_number']?.toString(),
      notes: (map['admin_notes'] ?? map['notes'])?.toString(),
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