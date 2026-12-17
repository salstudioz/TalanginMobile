import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../expenses/viewmodels/expenses_viewmodel.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../../members/viewmodels/members_viewmodel.dart';
import '../../settlements/viewmodels/settlements_viewmodel.dart';
import '../domain/balance_calculator.dart';
import '../models/balance_models.dart';

final activeGroupBalanceSummaryProvider =
    Provider<AsyncValue<GroupBalanceSummary?>>((ref) {
  final group = ref.watch(activeGroupProvider);
  if (group == null) return const AsyncData(null);

  final membersAsync = ref.watch(activeGroupMembersProvider);
  final expensesAsync = ref.watch(activeGroupExpensesProvider);
  final settlementsAsync = ref.watch(activeGroupSettlementsProvider);

  if (membersAsync.hasError) {
    return AsyncError(membersAsync.error!, membersAsync.stackTrace!);
  }
  if (expensesAsync.hasError) {
    return AsyncError(expensesAsync.error!, expensesAsync.stackTrace!);
  }
  if (settlementsAsync.hasError) {
    return AsyncError(settlementsAsync.error!, settlementsAsync.stackTrace!);
  }

  if (membersAsync.isLoading ||
      expensesAsync.isLoading ||
      settlementsAsync.isLoading) {
    if (!membersAsync.hasValue ||
        !expensesAsync.hasValue ||
        !settlementsAsync.hasValue) {
      return const AsyncLoading();
    }
  }

  final summary = BalanceCalculator.calculate(
    groupId: group.id,
    members: membersAsync.value ?? const [],
    expenses: expensesAsync.value ?? const [],
    settlements: settlementsAsync.value ?? const [],
  );
  return AsyncData(summary);
});

