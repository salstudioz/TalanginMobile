import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../profiles/viewmodels/app_preferences_viewmodel.dart';
import '../models/group_models.dart';
import '../repositories/group_repository.dart';

final userGroupsProvider = StreamProvider<List<GroupModel>>((ref) {
  final session = ref.watch(authSessionProvider).value;
  if (session == null) return Stream.value(const []);
  return ref
      .watch(groupRepositoryProvider)
      .watchAcceptedGroupsForUser(session.userId);
});

final activeGroupProvider = Provider<GroupModel?>((ref) {
  final groups = ref.watch(userGroupsProvider).value ?? const [];
  if (groups.isEmpty) return null;

  final preferredId = ref.watch(appPreferencesProvider).activeGroupId;
  if (preferredId != null) {
    for (final g in groups) {
      if (g.id == preferredId) return g;
    }
  }
  return groups.first;
});

class GroupActionViewModel extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<GroupModel> createGroup({
    required String name,
    String currency = 'IDR',
  }) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    final repo = ref.read(groupRepositoryProvider);
    final prefs = ref.read(appPreferencesProvider.notifier);
    state = const AsyncLoading();
    try {
      final group = await repo.createGroup(
        name: name,
        creatorUserId: session.userId,
        currency: currency,
        isOnline: isOnline,
      );
      await prefs.setActiveGroupId(group.id);
      if (ref.mounted) {
        state = const AsyncData(null);
      }
      return group;
    } catch (e, st) {
      if (ref.mounted) {
        state = AsyncError(e, st);
      }
      rethrow;
    }
  }

  Future<GroupModel> updateGroup({
    required String groupId,
    required String name,
    required String currency,
    required int expectedVersion,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    return ref.read(groupRepositoryProvider).updateGroup(
          groupId: groupId,
          actorUserId: session.userId,
          name: name,
          currency: currency,
          expectedVersion: expectedVersion,
          isOnline: isOnline,
        );
  }

  Future<GroupModel> regenerateInviteCode(String groupId) async {
    final session = ref.read(authSessionProvider).value!;
    return ref.read(groupRepositoryProvider).regenerateInviteCode(
          groupId: groupId,
          actorUserId: session.userId,
        );
  }

  Future<void> deleteGroup(String groupId) async {
    final session = ref.read(authSessionProvider).value!;
    final isOnline = ref.read(connectivityProvider).isOnline;
    final repo = ref.read(groupRepositoryProvider);
    final prefs = ref.read(appPreferencesProvider.notifier);
    final currentActive = ref.read(appPreferencesProvider).activeGroupId;
    await repo.deleteGroup(
      groupId: groupId,
      actorUserId: session.userId,
      isOnline: isOnline,
    );
    if (currentActive == groupId) {
      await prefs.setActiveGroupId(null);
    }
  }
}

final groupActionViewModelProvider =
    NotifierProvider<GroupActionViewModel, AsyncValue<void>>(
  GroupActionViewModel.new,
);

