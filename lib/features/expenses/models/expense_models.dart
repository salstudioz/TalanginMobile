import 'package:flutter/foundation.dart';
import '../../../shared/enums/talangin_enums.dart';

@immutable
class ExpenseModel {
  const ExpenseModel({
    required this.id,
    required this.groupId,
    required this.title,
    required this.amount,
    required this.paidBy,
    required this.createdBy,
    required this.splitMethod,
    required this.date,
    this.note,
    required this.version,
    this.isDeleted = false,
    this.syncStatus = SyncStatus.synced,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String groupId;
  final String title;
  final int amount;
  final String paidBy;
  final String createdBy;
  final SplitMethod splitMethod;
  final DateTime date;
  final String? note;
  final int version;
  final bool isDeleted;
  final SyncStatus syncStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  ExpenseModel copyWith({
    String? title,
    int? amount,
    String? paidBy,
    SplitMethod? splitMethod,
    DateTime? date,
    String? note,
    int? version,
    bool? isDeleted,
    SyncStatus? syncStatus,
    DateTime? updatedAt,
  }) {
    return ExpenseModel(
      id: id,
      groupId: groupId,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      paidBy: paidBy ?? this.paidBy,
      createdBy: createdBy,
      splitMethod: splitMethod ?? this.splitMethod,
      date: date ?? this.date,
      note: note ?? this.note,
      version: version ?? this.version,
      isDeleted: isDeleted ?? this.isDeleted,
      syncStatus: syncStatus ?? this.syncStatus,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

@immutable
class ExpenseShareModel {
  const ExpenseShareModel({
    required this.id,
    required this.expenseId,
    required this.memberId,
    required this.shareAmount,
  });

  final String id;
  final String expenseId;
  final String memberId;
  final int shareAmount;
}

@immutable
class ExpenseWithShares {
  const ExpenseWithShares({
    required this.expense,
    required this.shares,
  });

  final ExpenseModel expense;
  final List<ExpenseShareModel> shares;

  int shareForMember(String memberId) {
    for (final s in shares) {
      if (s.memberId == memberId) return s.shareAmount;
    }
    return 0;
  }

  bool get payerIsParticipant =>
      shares.any((s) => s.memberId == expense.paidBy && s.shareAmount > 0);
}

