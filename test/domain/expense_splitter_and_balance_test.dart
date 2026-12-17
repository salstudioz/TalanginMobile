import 'package:flutter_test/flutter_test.dart';
import 'package:talangin/core/errors/app_exception.dart';
import 'package:talangin/core/utils/rupiah_formatter.dart';
import 'package:talangin/features/balances/domain/balance_calculator.dart';
import 'package:talangin/features/expenses/domain/expense_splitter.dart';
import 'package:talangin/features/expenses/models/expense_models.dart';
import 'package:talangin/features/members/models/member_models.dart';
import 'package:talangin/features/profiles/models/profile_model.dart';
import 'package:talangin/features/settlements/models/settlement_models.dart';
import 'package:talangin/shared/enums/talangin_enums.dart';

GroupMemberModel _member(String id, String username, String name) {
  final now = DateTime.utc(2026, 12, 1);
  return GroupMemberModel(
    groupId: 'g1',
    userId: id,
    role: id == 'a' ? MemberRole.admin : MemberRole.member,
    status: MembershipStatus.accepted,
    joinedAt: now,
    updatedAt: now,
    profile: ProfileModel(
      id: id,
      username: username,
      displayName: name,
      createdAt: now,
      updatedAt: now,
    ),
  );
}

ExpenseWithShares _expense({
  required String id,
  required String title,
  required int amount,
  required String paidBy,
  required List<String> participants,
}) {
  final now = DateTime.utc(2026, 12, 1);
  final shares = ExpenseSplitter.splitEqually(
    amount: amount,
    participantIds: participants,
  );
  return ExpenseWithShares(
    expense: ExpenseModel(
      id: id,
      groupId: 'g1',
      title: title,
      amount: amount,
      paidBy: paidBy,
      createdBy: paidBy,
      splitMethod: SplitMethod.equal,
      date: now,
      version: 1,
      createdAt: now,
      updatedAt: now,
    ),
    shares: shares.entries
        .map(
          (e) => ExpenseShareModel(
            id: '$id-${e.key}',
            expenseId: id,
            memberId: e.key,
            shareAmount: e.value,
          ),
        )
        .toList(),
  );
}

void main() {
  final members = [
    _member('a', 'andi', 'Andi'),
    _member('b', 'bima', 'Bima'),
    _member('c', 'citra', 'Citra'),
    _member('d', 'dimas', 'Dimas'),
  ];

  test('Scenario 1: 4 members pay different categories -> exact balances & greedy transfers', () {
    final expenses = [
      _expense(
        id: 'e1',
        title: 'Tiket masuk',
        amount: 200000,
        paidBy: 'a',
        participants: ['a', 'b', 'c', 'd'],
      ),
      _expense(
        id: 'e2',
        title: 'Makan',
        amount: 160000,
        paidBy: 'b',
        participants: ['a', 'b', 'c', 'd'],
      ),
      _expense(
        id: 'e3',
        title: 'Wahana',
        amount: 120000,
        paidBy: 'c',
        participants: ['a', 'b', 'c', 'd'],
      ),
      _expense(
        id: 'e4',
        title: 'Tour guide',
        amount: 80000,
        paidBy: 'd',
        participants: ['a', 'b', 'c', 'd'],
      ),
    ];

    final summary = BalanceCalculator.calculate(
      groupId: 'g1',
      members: members,
      expenses: expenses,
      settlements: const [],
    );

    expect(summary.totalGroupExpense, 560000);
    expect(summary.balanceFor('a')!.netBalance, 60000);
    expect(summary.balanceFor('b')!.netBalance, 20000);
    expect(summary.balanceFor('c')!.netBalance, -20000);
    expect(summary.balanceFor('d')!.netBalance, -60000);

    // Matches Blueprint page 8 table: C->A 20k, D->A 40k, D->B 20k
    expect(summary.recommendedTransfers.length, 3);
    expect(summary.recommendedTransfers[0].fromMemberId, 'c');
    expect(summary.recommendedTransfers[0].toMemberId, 'a');
    expect(summary.recommendedTransfers[0].amount, 20000);

    expect(summary.recommendedTransfers[1].fromMemberId, 'd');
    expect(summary.recommendedTransfers[1].toMemberId, 'a');
    expect(summary.recommendedTransfers[1].amount, 40000);

    expect(summary.recommendedTransfers[2].fromMemberId, 'd');
    expect(summary.recommendedTransfers[2].toMemberId, 'b');
    expect(summary.recommendedTransfers[2].amount, 20000);

    // Every balance settles to 0 after applying recommended transfers
    final simulated = <String, int>{
      for (final b in summary.memberBalances) b.memberId: b.netBalance,
    };
    for (final t in summary.recommendedTransfers) {
      simulated[t.fromMemberId] = simulated[t.fromMemberId]! + t.amount;
      simulated[t.toMemberId] = simulated[t.toMemberId]! - t.amount;
    }
    expect(simulated.values.every((v) => v == 0), isTrue);
  });

  test('Scenario 2: Only 3 of 4 members share meal (D is excluded)', () {
    final expenses = [
      _expense(
        id: 'e1',
        title: 'Makan malam',
        amount: 150000,
        paidBy: 'a',
        participants: ['a', 'b', 'c'],
      ),
    ];

    final summary = BalanceCalculator.calculate(
      groupId: 'g1',
      members: members,
      expenses: expenses,
      settlements: const [],
    );

    expect(summary.balanceFor('a')!.totalShare, 50000);
    expect(summary.balanceFor('a')!.netBalance, 100000);
    expect(summary.balanceFor('b')!.netBalance, -50000);
    expect(summary.balanceFor('c')!.netBalance, -50000);
    expect(summary.balanceFor('d')!.totalShare, 0);
    expect(summary.balanceFor('d')!.netBalance, 0);
  });

  test('Scenario 3: Payer does NOT participate in the expense', () {
    final expenses = [
      _expense(
        id: 'e1',
        title: 'Tiket untuk B & C',
        amount: 200000,
        paidBy: 'a',
        participants: ['b', 'c'],
      ),
    ];

    final summary = BalanceCalculator.calculate(
      groupId: 'g1',
      members: members,
      expenses: expenses,
      settlements: const [],
    );

    expect(summary.balanceFor('a')!.totalPaid, 200000);
    expect(summary.balanceFor('a')!.totalShare, 0);
    expect(summary.balanceFor('a')!.netBalance, 200000);
    expect(summary.balanceFor('b')!.netBalance, -100000);
    expect(summary.balanceFor('c')!.netBalance, -100000);
  });

  test('Scenario 4: Non-divisible amount splits deterministically with exact integer sum', () {
    final shares = ExpenseSplitter.splitEqually(
      amount: 100,
      participantIds: ['c', 'a', 'b'],
    );
    expect(shares['a'], 34);
    expect(shares['b'], 33);
    expect(shares['c'], 33);
    expect(shares.values.fold<int>(0, (x, y) => x + y), 100);

    expect(
      () => ExpenseSplitter.validateCustomShares(
        amount: 100000,
        sharesByMember: {'a': 50000, 'b': 40000},
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('Scenario 6: Partial settlement updates balances; cancelling restores obligation', () {
    final now = DateTime.utc(2026, 12, 1);
    final expenses = [
      _expense(
        id: 'e1',
        title: 'Hotel',
        amount: 120000,
        paidBy: 'a',
        participants: ['a', 'd'],
      ),
    ];

    // Before settlement: A +60k, D -60k
    final partial = SettlementModel(
      id: 's1',
      groupId: 'g1',
      fromMember: 'd',
      toMember: 'a',
      amount: 60000,
      paidAmount: 25000,
      status: SettlementStatus.partial,
      createdBy: 'd',
      paidAt: now,
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    final afterPartial = BalanceCalculator.calculate(
      groupId: 'g1',
      members: [members[0], members[3]],
      expenses: expenses,
      settlements: [partial],
    );
    expect(afterPartial.balanceFor('d')!.netBalance, -35000);
    expect(afterPartial.balanceFor('a')!.netBalance, 35000);
    expect(afterPartial.recommendedTransfers.single.amount, 35000);

    // Cancel settlement -> returns full 60k obligation
    final cancelled = partial.copyWith(status: SettlementStatus.cancelled);
    final afterCancel = BalanceCalculator.calculate(
      groupId: 'g1',
      members: [members[0], members[3]],
      expenses: expenses,
      settlements: [cancelled],
    );
    expect(afterCancel.balanceFor('d')!.netBalance, -60000);
    expect(afterCancel.balanceFor('a')!.netBalance, 60000);
  });

  test('RupiahFormatter formats signed and unsigned integer amounts without floats', () {
    expect(RupiahFormatter.format(200000), 'Rp200.000');
    expect(RupiahFormatter.format(60000, signed: true), '+Rp60.000');
    expect(RupiahFormatter.format(-20000, signed: true), '−Rp20.000');
    expect(RupiahFormatter.tryParseInt('Rp 150.000'), 150000);
  });

  test('buildIndividualPlans & previewAfterTransfers allow splitting A -> B 1k + C 1k cleanly', () {
    // Setup: A owes 2000, D owes 1000; B owed 2000, C owed 1000.
    // B paid 3000 for [A, B, D] (1000 each -> B +2000, A -1000, D -1000)
    // C paid 2000 for [A, C] (1000 each -> C +1000, A total -2000)
    final expenses = [
      ExpenseWithShares(
        expense: ExpenseModel(
          id: 'eb',
          groupId: 'g1',
          title: 'Biaya B',
          amount: 3000,
          paidBy: 'b',
          createdBy: 'b',
          splitMethod: SplitMethod.equal,
          date: DateTime.utc(2026, 12, 1),
          version: 1,
          createdAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 1),
        ),
        shares: const [
          ExpenseShareModel(id: 's1', expenseId: 'eb', memberId: 'a', shareAmount: 1000),
          ExpenseShareModel(id: 's2', expenseId: 'eb', memberId: 'b', shareAmount: 1000),
          ExpenseShareModel(id: 's3', expenseId: 'eb', memberId: 'd', shareAmount: 1000),
        ],
      ),
      ExpenseWithShares(
        expense: ExpenseModel(
          id: 'ec',
          groupId: 'g1',
          title: 'Biaya C',
          amount: 2000,
          paidBy: 'c',
          createdBy: 'c',
          splitMethod: SplitMethod.equal,
          date: DateTime.utc(2026, 12, 1),
          version: 1,
          createdAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 1),
        ),
        shares: const [
          ExpenseShareModel(id: 's4', expenseId: 'ec', memberId: 'a', shareAmount: 1000),
          ExpenseShareModel(id: 's5', expenseId: 'ec', memberId: 'c', shareAmount: 1000),
        ],
      ),
    ];

    final summary = BalanceCalculator.calculate(
      groupId: 'g1',
      members: members,
      expenses: expenses,
      settlements: const [],
    );

    expect(summary.balanceFor('a')!.netBalance, -2000);
    expect(summary.balanceFor('b')!.netBalance, 2000);
    expect(summary.balanceFor('c')!.netBalance, 1000);
    expect(summary.balanceFor('d')!.netBalance, -1000);

    final plans = BalanceCalculator.buildIndividualPlans(summary);
    final planA = plans.firstWhere((p) => p.payer.memberId == 'a');
    expect(planA.totalOwed, 2000);
    expect(
      planA.suggestedByGreedy.values.fold<int>(0, (s, v) => s + v),
      2000,
    );
    expect(planA.creditors.length, 2);

    // Option 1: A pays B 2000 -> leaves D -> C 1000
    final singleCreditorPreview = BalanceCalculator.previewAfterTransfers(
      summary: summary,
      fromMemberId: 'a',
      paymentsToRecipients: const {'b': 2000},
    );
    expect(singleCreditorPreview.projectedBalances['a'], 0);
    expect(singleCreditorPreview.projectedBalances['b'], 0);
    expect(singleCreditorPreview.remainingTransfers.single.fromMemberId, 'd');
    expect(singleCreditorPreview.remainingTransfers.single.toMemberId, 'c');
    expect(singleCreditorPreview.remainingTransfers.single.amount, 1000);

    // Option 2: A instead splits payment B 1000 + C 1000 -> leaves D -> B 1000
    final preview = BalanceCalculator.previewAfterTransfers(
      summary: summary,
      fromMemberId: 'a',
      paymentsToRecipients: const {'b': 1000, 'c': 1000},
    );
    expect(preview.projectedBalances['a'], 0);
    expect(preview.projectedBalances['b'], 1000);
    expect(preview.projectedBalances['c'], 0);
    expect(preview.projectedBalances['d'], -1000);
    expect(preview.remainingTransfers.single.fromMemberId, 'd');
    expect(preview.remainingTransfers.single.toMemberId, 'b');
    expect(preview.remainingTransfers.single.amount, 1000);
  });
}

