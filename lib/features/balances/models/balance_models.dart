import 'package:flutter/foundation.dart';
import '../../../shared/enums/talangin_enums.dart';

@immutable
class BalanceTraceEntry {
  const BalanceTraceEntry({
    required this.referenceId,
    required this.title,
    required this.date,
    required this.amount,
    required this.kind,
    this.subtitle,
  });

  final String referenceId;
  final String title;
  final DateTime date;
  final int amount;
  final BalanceTraceKind kind;
  final String? subtitle;
}

enum BalanceTraceKind {
  paidExpense,
  owedShare,
  settlementPaid,
  settlementReceived,
}

@immutable
class MemberBalance {
  const MemberBalance({
    required this.memberId,
    required this.username,
    required this.displayName,
    required this.membershipStatus,
    required this.totalPaid,
    required this.totalShare,
    required this.settlementPaidOut,
    required this.settlementReceivedIn,
    required this.netBalance,
    required this.traces,
  });

  final String memberId;
  final String username;
  final String displayName;
  final MembershipStatus membershipStatus;
  final int totalPaid;
  final int totalShare;
  final int settlementPaidOut;
  final int settlementReceivedIn;

  /// Remaining net balance after expenses and completed/partial settlements:
  /// (totalPaid - totalShare) + settlementPaidOut - settlementReceivedIn.
  /// Positive = entitled to receive, Negative = needs to pay, 0 = settled.
  final int netBalance;

  final List<BalanceTraceEntry> traces;

  int get rawExpenseBalance => totalPaid - totalShare;

  BalanceDirection get direction {
    if (netBalance > 0) return BalanceDirection.receiving;
    if (netBalance < 0) return BalanceDirection.paying;
    return BalanceDirection.settled;
  }
}

@immutable
class RecommendedTransfer {
  const RecommendedTransfer({
    required this.fromMemberId,
    required this.fromUsername,
    required this.fromDisplayName,
    required this.toMemberId,
    required this.toUsername,
    required this.toDisplayName,
    required this.amount,
  });

  final String fromMemberId;
  final String fromUsername;
  final String fromDisplayName;
  final String toMemberId;
  final String toUsername;
  final String toDisplayName;
  final int amount;
}

@immutable
class GroupBalanceSummary {
  const GroupBalanceSummary({
    required this.groupId,
    required this.totalGroupExpense,
    required this.memberBalances,
    required this.recommendedTransfers,
  });

  final String groupId;
  final int totalGroupExpense;
  final List<MemberBalance> memberBalances;
  final List<RecommendedTransfer> recommendedTransfers;

  bool get isAllSettled =>
      memberBalances.every((b) => b.netBalance == 0) &&
      recommendedTransfers.isEmpty;

  MemberBalance? balanceFor(String memberId) {
    for (final b in memberBalances) {
      if (b.memberId == memberId) return b;
    }
    return null;
  }
}

@immutable
class CreditorReceivable {
  const CreditorReceivable({
    required this.memberId,
    required this.username,
    required this.displayName,
    required this.remainingReceivable,
  });

  final String memberId;
  final String username;
  final String displayName;
  final int remainingReceivable;
}

@immutable
class IndividualPayablePlan {
  const IndividualPayablePlan({
    required this.payer,
    required this.creditors,
    required this.suggestedByGreedy,
  });

  final MemberBalance payer;
  final List<CreditorReceivable> creditors;
  final Map<String, int> suggestedByGreedy;

  int get totalOwed => payer.netBalance < 0 ? -payer.netBalance : 0;
}

@immutable
class BalancePreviewResult {
  const BalancePreviewResult({
    required this.projectedBalances,
    required this.remainingTransfers,
  });

  final Map<String, int> projectedBalances;
  final List<RecommendedTransfer> remainingTransfers;
}

