import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/viewmodels/auth_viewmodel.dart';
import '../../groups/viewmodels/groups_viewmodel.dart';
import '../../profiles/models/profile_model.dart';
import '../../profiles/repositories/profile_repository.dart';
import '../models/member_models.dart';
import '../repositories/member_repository.dart';

final activeGroupMembersProvider =
    StreamProvider<List<GroupMemberModel>>((ref) {
  final session = ref.watch(authSessionProvider).value;
  final group = ref.watch(activeGroupProvider);
  if (session == null || group == null) return Stream.value(const []);
  return ref.watch(memberRepositoryProvider).watchGroupMembers(
        groupId: group.id,
        actorUserId: session.userId,
      );
});

final currentUserMemberProvider = Provider<GroupMemberModel?>((ref) {
  final session = ref.watch(authSessionProvider).value;
  final members = ref.watch(activeGroupMembersProvider).value ?? const [];
  if (session == null) return null;
  for (final m in members) {
    if (m.userId == session.userId) return m;
  }
  return null;
});

final isCurrentUserGroupAdminProvider = Provider<bool>((ref) {
  return ref.watch(currentUserMemberProvider)?.isAdmin ?? false;
});

class MemberActionViewModel extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<List<ProfileModel>> searchByUsername(String query) {
    final session = ref.read(authSessionProvider).value;
    if (session == null) return Future.value(const []);
    return ref.read(profileRepositoryProvider).searchByUsername(
          query: query,
          excludeUserId: session.userId,
        );
  }

  Future<String> removeOrArchiveMember({
    required String groupId,
    required String targetUserId,
    bool archive = false,
    String? replacementUserId,
  }) async {
    final session = ref.read(authSessionProvider).value!;
    return ref.read(memberRepositoryProvider).removeOrArchiveMember(
          groupId: groupId,
          actorUserId: session.userId,
          targetUserId: targetUserId,
          archive: archive,
          replacementUserId: replacementUserId,
        );
  }
}

final memberActionViewModelProvider =
    NotifierProvider<MemberActionViewModel, AsyncValue<void>>(
  MemberActionViewModel.new,
);

