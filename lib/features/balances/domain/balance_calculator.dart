import '../../../shared/enums/talangin_enums.dart';
import '../../expenses/models/expense_models.dart';
import '../../members/models/member_models.dart';
import '../../settlements/models/settlement_models.dart';
import '../models/balance_models.dart';

/// Pure domain service for computing member balances, full transaction traceability,
/// and greedy settlement transfer recommendations.
/// All calculations use exact integer rupiah.
abstract final class BalanceCalculator {
  static GroupBalanceSummary calculate({
    required String groupId,
    required List<GroupMemberModel> members,
    required List<ExpenseWithShares> expenses,
    required List<SettlementModel> settlements,
  }) {
    final activeExpenses =
        expenses.where((e) => !e.expense.isDeleted).toList(growable: false);

    final memberMap = <String, GroupMemberModel>{
      for (final m in members)
        if (m.canAppearInLedger) m.userId: m,
    };

    // Collect every referenced member ID (in case an expense references someone archived).
    final allIds = <String>{...memberMap.keys};
    for (final item in activeExpenses) {
      allIds.add(item.expense.paidBy);
      for (final share in item.shares) {
        allIds.add(share.memberId);
      }
    }
    for (final s in settlements) {
      if (s.status != SettlementStatus.cancelled) {
        allIds.add(s.fromMember);
        allIds.add(s.toMember);
      }
    }

    final paidByMember = <String, int>{for (final id in allIds) id: 0};
    final shareByMember = <String, int>{for (final id in allIds) id: 0};
    final settledOutByMember = <String, int>{for (final id in allIds) id: 0};
    final settledInByMember = <String, int>{for (final id in allIds) id: 0};
    final tracesByMember = <String, List<BalanceTraceEntry>>{
      for (final id in allIds) id: [],
    };

    var totalGroupExpense = 0;

    for (final item in activeExpenses) {
      final exp = item.expense;
      totalGroupExpense += exp.amount;
      paidByMember[exp.paidBy] = (paidByMember[exp.paidBy] ?? 0) + exp.amount;
      tracesByMember[exp.paidBy]?.add(
        BalanceTraceEntry(
          referenceId: exp.id,
          title: exp.title,
          date: exp.date,
          amount: exp.amount,
          kind: BalanceTraceKind.paidExpense,
          subtitle: 'Membayar pengeluaran',
        ),
      );

      for (final share in item.shares) {
        if (share.shareAmount <= 0) continue;
        shareByMember[share.memberId] =
            (shareByMember[share.memberId] ?? 0) + share.shareAmount;
        final payerName =
            memberMap[exp.paidBy]?.displayName ?? 'Anggota';
        tracesByMember[share.memberId]?.add(
          BalanceTraceEntry(
            referenceId: exp.id,
            title: exp.title,
            date: exp.date,
            amount: share.shareAmount,
            kind: BalanceTraceKind.owedShare,
            subtitle: 'Bagian tanggungan (dibayar $payerName)',
          ),
        );
      }
    }

    for (final s in settlements) {
      final paid = s.effectivePaidAmount;
      if (paid <= 0) continue;

      settledOutByMember[s.fromMember] =
          (settledOutByMember[s.fromMember] ?? 0) + paid;
      settledInByMember[s.toMember] =
          (settledInByMember[s.toMember] ?? 0) + paid;

      final toName = memberMap[s.toMember]?.displayName ?? 'Anggota';
      final fromName = memberMap[s.fromMember]?.displayName ?? 'Anggota';
      final when = s.paidAt ?? s.updatedAt;

      tracesByMember[s.fromMember]?.add(
        BalanceTraceEntry(
          referenceId: s.id,
          title: 'Pelunasan ke $toName',
          date: when,
          amount: paid,
          kind: BalanceTraceKind.settlementPaid,
          subtitle: s.status == SettlementStatus.partial
              ? 'Pelunasan sebagian'
              : 'Pelunasan selesai',
        ),
      );

      tracesByMember[s.toMember]?.add(
        BalanceTraceEntry(
          referenceId: s.id,
          title: 'Diterima dari $fromName',
          date: when,
          amount: paid,
          kind: BalanceTraceKind.settlementReceived,
          subtitle: s.status == SettlementStatus.partial
              ? 'Pelunasan sebagian'
              : 'Pelunasan selesai',
        ),
      );
    }

    final balances = <MemberBalance>[];
    for (final id in allIds) {
      final member = memberMap[id];
      final paid = paidByMember[id] ?? 0;
      final share = shareByMember[id] ?? 0;
      final outAmt = settledOutByMember[id] ?? 0;
      final inAmt = settledInByMember[id] ?? 0;
      final net = (paid - share) + outAmt - inAmt;

      final traces = List<BalanceTraceEntry>.from(tracesByMember[id] ?? const [])
        ..sort((a, b) => b.date.compareTo(a.date));

      balances.add(
        MemberBalance(
          memberId: id,
          username: member?.username ?? id,
          displayName: member?.displayName ?? 'Eks-Anggota',
          membershipStatus:
              member?.status ?? MembershipStatus.removed,
          totalPaid: paid,
          totalShare: share,
          settlementPaidOut: outAmt,
          settlementReceivedIn: inAmt,
          netBalance: net,
          traces: traces,
        ),
      );
    }

    // Sort: creditors (highest positive) first, then settled, then debtors (most negative).
    balances.sort((a, b) {
      final cmp = b.netBalance.compareTo(a.netBalance);
      if (cmp != 0) return cmp;
      return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    });

    final transfers = _greedyMatchTransfers(balances);

    return GroupBalanceSummary(
      groupId: groupId,
      totalGroupExpense: totalGroupExpense,
      memberBalances: balances,
      recommendedTransfers: transfers,
    );
  }

  /// Builds flexible per-debtor views so a payer (e.g. A owing Rp2.000) can either
  /// follow the greedy suggestion or split payment across multiple creditors (e.g. B Rp1.000 + C Rp1.000)
  /// with full visibility into each creditor's remaining receivable.
  static List<IndividualPayablePlan> buildIndividualPlans(
    GroupBalanceSummary summary,
  ) {
    final creditors = summary.memberBalances
        .where((b) => b.netBalance > 0)
        .map(
          (b) => CreditorReceivable(
            memberId: b.memberId,
            username: b.username,
            displayName: b.displayName,
            remainingReceivable: b.netBalance,
          ),
        )
        .toList(growable: false);

    if (creditors.isEmpty) return const [];

    final debtors = summary.memberBalances
        .where((b) => b.netBalance < 0)
        .toList(growable: false);

    return debtors.map((debtor) {
      final greedyForPayer = <String, int>{};
      for (final t in summary.recommendedTransfers) {
        if (t.fromMemberId == debtor.memberId) {
          greedyForPayer[t.toMemberId] =
              (greedyForPayer[t.toMemberId] ?? 0) + t.amount;
        }
      }
      return IndividualPayablePlan(
        payer: debtor,
        creditors: creditors,
        suggestedByGreedy: greedyForPayer,
      );
    }).toList(growable: false);
  }

  /// Simulates exact post-transfer member net balances and remaining greedy transfers
  /// after [fromMemberId] pays custom integer amounts to [paymentsToRecipients].
  static BalancePreviewResult previewAfterTransfers({
    required GroupBalanceSummary summary,
    required String fromMemberId,
    required Map<String, int> paymentsToRecipients,
  }) {
    final adjusted = <MemberBalance>[];
    final projectedMap = <String, int>{};

    var totalOutFromPayer = 0;
    for (final entry in paymentsToRecipients.entries) {
      if (entry.key == fromMemberId || entry.value <= 0) continue;
      totalOutFromPayer += entry.value;
    }

    for (final b in summary.memberBalances) {
      var delta = 0;
      if (b.memberId == fromMemberId) {
        delta += totalOutFromPayer;
      }
      final received = paymentsToRecipients[b.memberId] ?? 0;
      if (b.memberId != fromMemberId && received > 0) {
        delta -= received;
      }
      final newNet = b.netBalance + delta;
      projectedMap[b.memberId] = newNet;
      adjusted.add(
        MemberBalance(
          memberId: b.memberId,
          username: b.username,
          displayName: b.displayName,
          membershipStatus: b.membershipStatus,
          totalPaid: b.totalPaid,
          totalShare: b.totalShare,
          settlementPaidOut:
              b.settlementPaidOut + (b.memberId == fromMemberId ? totalOutFromPayer : 0),
          settlementReceivedIn: b.settlementReceivedIn +
              (b.memberId != fromMemberId && received > 0 ? received : 0),
          netBalance: newNet,
          traces: b.traces,
        ),
      );
    }

    return BalancePreviewResult(
      projectedBalances: projectedMap,
      remainingTransfers: _greedyMatchTransfers(adjusted),
    );
  }

  /// Greedy matching per Blueprint Section 05:
  /// Separates debtors (netBalance < 0) and creditors (netBalance > 0),
  /// matching minimum of remaining obligation and receivable until all settle to 0.
  static List<RecommendedTransfer> _greedyMatchTransfers(
    List<MemberBalance> balances,
  ) {
    final creditors = balances
        .where((b) => b.netBalance > 0)
        .map((b) => _MutableLedgerParty(b, b.netBalance))
        .toList()
      ..sort((a, b) {
        final cmp = b.remaining.compareTo(a.remaining);
        if (cmp != 0) return cmp;
        return a.balance.memberId.compareTo(b.balance.memberId);
      });

    final debtors = balances
        .where((b) => b.netBalance < 0)
        .map((b) => _MutableLedgerParty(b, -b.netBalance))
        .toList()
      ..sort((a, b) {
        final cmp = a.remaining.compareTo(b.remaining);
        if (cmp != 0) return cmp;
        return a.balance.memberId.compareTo(b.balance.memberId);
      });

    final transfers = <RecommendedTransfer>[];
    var dIdx = 0;
    var cIdx = 0;

    while (dIdx < debtors.length && cIdx < creditors.length) {
      final debtor = debtors[dIdx];
      final creditor = creditors[cIdx];

      final transferAmount = debtor.remaining < creditor.remaining
          ? debtor.remaining
          : creditor.remaining;

      if (transferAmount > 0) {
        transfers.add(
          RecommendedTransfer(
            fromMemberId: debtor.balance.memberId,
            fromUsername: debtor.balance.username,
            fromDisplayName: debtor.balance.displayName,
            toMemberId: creditor.balance.memberId,
            toUsername: creditor.balance.username,
            toDisplayName: creditor.balance.displayName,
            amount: transferAmount,
          ),
        );
      }

      debtor.remaining -= transferAmount;
      creditor.remaining -= transferAmount;

      if (debtor.remaining == 0) dIdx++;
      if (creditor.remaining == 0) cIdx++;
    }

    return transfers;
  }
}

class _MutableLedgerParty {
  _MutableLedgerParty(this.balance, this.remaining);
  final MemberBalance balance;
  int remaining;
}

