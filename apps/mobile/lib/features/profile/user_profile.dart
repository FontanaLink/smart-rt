import 'package:flutter/foundation.dart';

@immutable
class UserProfile {
  final String id;
  final String rtId;
  final String? householdId;
  final String role;

  const UserProfile({
    required this.id,
    required this.rtId,
    this.householdId,
    required this.role,
  });

  bool get isPengurus =>
      role == 'sekretaris' ||
      role == 'bendahara' ||
      role == 'ketua_rt' ||
      role == 'super_admin';

  bool get canManageAnnouncements =>
      role == 'sekretaris' || role == 'ketua_rt' || role == 'super_admin';

  bool get canManageFinance =>
      role == 'bendahara' || role == 'ketua_rt' || role == 'super_admin';

  /// Sekretaris, Ketua RT, Super Admin can process & issue letter numbers.
  bool get canProcessLetters =>
      role == 'sekretaris' || role == 'ketua_rt' || role == 'super_admin';

  /// All pengurus can update citizen report status.
  bool get canProcessReports => isPengurus;

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      id: map['id'] as String,
      rtId: map['rt_id'] as String,
      householdId: map['household_id'] as String?,
      role: map['role'] as String,
    );
  }
}