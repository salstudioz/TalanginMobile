import 'package:flutter/foundation.dart';
import '../../../shared/enums/talangin_enums.dart';

@immutable
class SettlementModel {
  const SettlementModel({
    required this.id,
    required this.groupId,
    required this.fromMember,
    required this.toMember,
    required this.amount,
    required this.paidAmount,
    required this.status,
    this.note,
    required this.createdBy,
    this.paidAt,
    required this.version,
    this.syncStatus = SyncStatus.synced,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String groupId;
  final String fromMember;
  final String toMember;
  final int amount;
  final int paidAmount;
  final SettlementStatus status;
  final String? note;
  final String createdBy;
  final DateTime? paidAt;
  final int version;
  final SyncStatus syncStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  int get remainingAmount => (amount - paidAmount).clamp(0, amount);

  /// Only non-cancelled settlements contribute their [paidAmount] to balance math.
  int get effectivePaidAmount =>
      status == SettlementStatus.cancelled ? 0 : paidAmount;

  SettlementModel copyWith({
    int? amount,
    int? paidAmount,
    SettlementStatus? status,
    String? note,
    DateTime? paidAt,
    int? version,
    SyncStatus? syncStatus,
    DateTime? updatedAt,
  }) {
    return SettlementModel(
      id: id,
      groupId: groupId,
      fromMember: fromMember,
      toMember: toMember,
      amount: amount ?? this.amount,
      paidAmount: paidAmount ?? this.paidAmount,
      status: status ?? this.status,
      note: note ?? this.note,
      createdBy: createdBy,
      paidAt: paidAt ?? this.paidAt,
      version: version ?? this.version,
      syncStatus: syncStatus ?? this.syncStatus,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

