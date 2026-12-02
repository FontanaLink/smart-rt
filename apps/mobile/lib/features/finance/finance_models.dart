class DuesBill {
  final String id;
  final String rtId;
  final String householdId;
  final String title;
  final String period;
  final int amount;
  final String status; // unpaid, pending, paid, overdue
  final DateTime? dueDate;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  const DuesBill({
    required this.id,
    required this.rtId,
    required this.householdId,
    required this.title,
    required this.period,
    required this.amount,
    required this.status,
    this.dueDate,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  factory DuesBill.fromMap(Map<String, dynamic> map) {
    final rawAmount = map['amount'];
    final parsedAmount = rawAmount is num
        ? rawAmount.toInt()
        : int.tryParse(rawAmount?.toString() ?? '0') ?? 0;

    return DuesBill(
      id: map['id'] as String,
      rtId: map['rt_id'] as String,
      householdId: (map['household_id'] ?? '').toString(),
      title: (map['title'] ?? map['description'] ?? 'Iuran Bulanan RT').toString(),
      period: (map['period'] ?? map['bill_month'] ?? '-').toString(),
      amount: parsedAmount,
      status: (map['status'] ?? 'unpaid').toString(),
      dueDate: map['due_date'] != null
          ? DateTime.tryParse(map['due_date'].toString())
          : null,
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

class DuesPayment {
  final String id;
  final String rtId;
  final String billId;
  final String householdId;
  final int amount;
  final String proofUrl;
  final String status; // pending, verified, rejected
  final String? notes;
  final String? createdBy;
  final String? verifiedBy;
  final DateTime? verifiedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  const DuesPayment({
    required this.id,
    required this.rtId,
    required this.billId,
    required this.householdId,
    required this.amount,
    required this.proofUrl,
    required this.status,
    this.notes,
    this.createdBy,
    this.verifiedBy,
    this.verifiedAt,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  factory DuesPayment.fromMap(Map<String, dynamic> map) {
    final rawAmount = map['amount'];
    final parsedAmount = rawAmount is num
        ? rawAmount.toInt()
        : int.tryParse(rawAmount?.toString() ?? '0') ?? 0;

    return DuesPayment(
      id: map['id'] as String,
      rtId: map['rt_id'] as String,
      billId: (map['bill_id'] ?? map['dues_bill_id'] ?? '').toString(),
      householdId: (map['household_id'] ?? '').toString(),
      amount: parsedAmount,
      proofUrl: (map['proof_url'] ?? map['attachment_url'] ?? '').toString(),
      status: (map['status'] ?? 'pending').toString(),
      notes: map['notes']?.toString(),
      createdBy: map['created_by']?.toString(),
      verifiedBy: map['verified_by']?.toString(),
      verifiedAt: map['verified_at'] != null
          ? DateTime.tryParse(map['verified_at'].toString())
          : null,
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

class CashLedgerEntry {
  final String id;
  final String rtId;
  final String type; // income | expense
  final String category;
  final String description;
  final int amount;
  final DateTime? transactionDate;
  final String? attachmentUrl;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  const CashLedgerEntry({
    required this.id,
    required this.rtId,
    required this.type,
    required this.category,
    required this.description,
    required this.amount,
    this.transactionDate,
    this.attachmentUrl,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  bool get isIncome => type == 'income' || type == 'masuk';

  factory CashLedgerEntry.fromMap(Map<String, dynamic> map) {
    final rawAmount = map['amount'];
    final parsedAmount = rawAmount is num
        ? rawAmount.toInt()
        : int.tryParse(rawAmount?.toString() ?? '0') ?? 0;

    return CashLedgerEntry(
      id: map['id'] as String,
      rtId: map['rt_id'] as String,
      type: (map['type'] ?? 'income').toString(),
      category: (map['category'] ?? 'Umum').toString(),
      description: (map['description'] ?? '').toString(),
      amount: parsedAmount,
      transactionDate: map['transaction_date'] != null
          ? DateTime.tryParse(map['transaction_date'].toString())
          : (map['created_at'] != null
              ? DateTime.tryParse(map['created_at'].toString())
              : null),
      attachmentUrl: map['attachment_url']?.toString(),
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

String formatRupiah(num amount) {
  final isNegative = amount < 0;
  final absVal = amount.abs().round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < absVal.length; i++) {
    final reverseIdx = absVal.length - i;
    buffer.write(absVal[i]);
    if (reverseIdx > 1 && reverseIdx % 3 == 1) {
      buffer.write('.');
    }
  }
  return '${isNegative ? '-' : ''}Rp ${buffer.toString()}';
}

String formatShortDate(DateTime? date) {
  if (date == null) return '-';
  final local = date.toLocal();
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];
  final m = months[local.month - 1];
  return '${local.day} $m ${local.year}';
}