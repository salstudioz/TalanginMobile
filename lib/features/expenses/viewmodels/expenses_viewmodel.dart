import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../../shared/enums/talangin_enums.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../models/expense_models.dart';
import '../repositories/expense_repository.dart';

final activeGroupExpensesProvider =
    StreamProvider<List<ExpenseWithShares>>((ref) {
  final session = ref.watch(authSessionProvider).value;
  final group = ref.watch(activeGroupProvider);
  if (session == null || group == null) return Stream.value(const []);
  return ref.watch(expenseRepositoryProvider).watchGroupExpenses(
        groupId: group.id,
        actorUserId: session.userId,
      );
});

final expenseDetailProvider =
    FutureProvider.family<ExpenseWithShares, String>((ref, expenseId) async {
  final session = ref.watch(authSessionProvider).value;
  if (session == null) {
    throw StateError('Belum masuk.');
  }
  // Watch active expenses so detail auto-refreshes when edited
  ref.watch(activeGroupExpensesProvider);
  return ref.read(expenseRepositoryProvider).getExpense(
        expenseId: expenseId,
        actorUserId: session.userId,
      );
});

class ExpenseActionViewModel extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<ExpenseWithShares> createExpense({
    required String groupId,
    required String title,
    required int amount,
    required String paidBy,
    required SplitMethod splitMethod,
    required Map<String, int> sharesByMember,
    required DateTime date,
    String? note,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    state = const AsyncLoading();
    try {
      final res = await ref.read(expenseRepositoryProvider).createExpense(
            groupId: groupId,
            actorUserId: session.userId,
            title: title,
            amount: amount,
            paidBy: paidBy,
            splitMethod: splitMethod,
            sharesByMember: sharesByMember,
            date: date,
            note: note,
            isOnline: isOnline,
          );
      state = const AsyncData(null);
      return res;
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<ExpenseWithShares> updateExpense({
    required String expenseId,
    required int expectedVersion,
    required String title,
    required int amount,
    required String paidBy,
    required SplitMethod splitMethod,
    required Map<String, int> sharesByMember,
    required DateTime date,
    String? note,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    state = const AsyncLoading();
    try {
      final res = await ref.read(expenseRepositoryProvider).updateExpense(
            expenseId: expenseId,
            actorUserId: session.userId,
            expectedVersion: expectedVersion,
            title: title,
            amount: amount,
            paidBy: paidBy,
            splitMethod: splitMethod,
            sharesByMember: sharesByMember,
            date: date,
            note: note,
            isOnline: isOnline,
          );
      state = const AsyncData(null);
      return res;
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> deleteExpense({
    required String expenseId,
    required int expectedVersion,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    state = const AsyncLoading();
    try {
      await ref.read(expenseRepositoryProvider).deleteExpense(
            expenseId: expenseId,
            actorUserId: session.userId,
            expectedVersion: expectedVersion,
            isOnline: isOnline,
          );
      state = const AsyncData(null);
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }
}

final expenseActionViewModelProvider =
    NotifierProvider<ExpenseActionViewModel, AsyncValue<void>>(
  ExpenseActionViewModel.new,
);

