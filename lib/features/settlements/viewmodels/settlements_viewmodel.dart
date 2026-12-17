import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../models/settlement_models.dart';
import '../repositories/settlement_repository.dart';

final activeGroupSettlementsProvider =
    StreamProvider<List<SettlementModel>>((ref) {
  final session = ref.watch(authSessionProvider).value;
  final group = ref.watch(activeGroupProvider);
  if (session == null || group == null) return Stream.value(const []);
  return ref.watch(settlementRepositoryProvider).watchGroupSettlements(
        groupId: group.id,
        actorUserId: session.userId,
      );
});

class SettlementActionViewModel extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<SettlementModel> recordSettlement({
    required String groupId,
    required String fromMember,
    required String toMember,
    required int targetAmount,
    required int paidAmount,
    String? note,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    final repo = ref.read(settlementRepositoryProvider);
    state = const AsyncLoading();
    try {
      final res = await repo.recordSettlement(
        groupId: groupId,
        actorUserId: session.userId,
        fromMember: fromMember,
        toMember: toMember,
        targetAmount: targetAmount,
        paidAmount: paidAmount,
        note: note,
        isOnline: isOnline,
      );
      if (ref.mounted) {
        state = const AsyncData(null);
      }
      return res;
    } catch (e, st) {
      if (ref.mounted) {
        state = AsyncError(e, st);
      }
      rethrow;
    }
  }

  Future<void> recordSplitPayments({
    required String groupId,
    required String fromMember,
    required Map<String, int> paymentsByRecipient,
    String? note,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    final repo = ref.read(settlementRepositoryProvider);
    state = const AsyncLoading();
    try {
      for (final entry in paymentsByRecipient.entries) {
        if (entry.value <= 0) continue;
        await repo.recordSettlement(
          groupId: groupId,
          actorUserId: session.userId,
          fromMember: fromMember,
          toMember: entry.key,
          targetAmount: entry.value,
          paidAmount: entry.value,
          note: note,
          isOnline: isOnline,
        );
      }
      if (ref.mounted) {
        state = const AsyncData(null);
      }
    } catch (e, st) {
      if (ref.mounted) {
        state = AsyncError(e, st);
      }
      rethrow;
    }
  }

  Future<SettlementModel> addPayment({
    required String settlementId,
    required int additionalPaidAmount,
    required int expectedVersion,
    String? note,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    return ref.read(settlementRepositoryProvider).addPayment(
          settlementId: settlementId,
          actorUserId: session.userId,
          additionalPaidAmount: additionalPaidAmount,
          expectedVersion: expectedVersion,
          note: note,
          isOnline: isOnline,
        );
  }

  Future<SettlementModel> cancelSettlement({
    required String settlementId,
    required int expectedVersion,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    return ref.read(settlementRepositoryProvider).cancelSettlement(
          settlementId: settlementId,
          actorUserId: session.userId,
          expectedVersion: expectedVersion,
          isOnline: isOnline,
        );
  }
}

final settlementActionViewModelProvider =
    NotifierProvider<SettlementActionViewModel, AsyncValue<void>>(
  SettlementActionViewModel.new,
);

